#!/usr/bin/env bash
# UAT-06. Run after make release on Linux, using only the packaged executable.
set -euo pipefail
umask 077
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
work=$(realpath "$work")
(cd .lake/release && sha256sum -c SHA256SUMS)
tar -xzf .lake/release/webmcp-id-linux-x86_64.tar.gz -C "$work" agent-id
cd "$work"
db="$work/decisions.sqlite"
./agent-id doctor | jq -e '.status == "ready"' >/dev/null

cat > policy.json <<'JSON'
{"tenant":"demo","version":"r1","audience":"https://report.example","authority":"did:web:issuer.example",
"rules":[{"action":"read","resource":"report:7","method":"GET","principals":["subject-23"]}]}
JSON
./agent-id init "$db" < policy.json >/dev/null
enroll() {
  local name=$1 role=$2
  ./agent-id keygen "$name.key" "did:web:$name.example" > "$name.json"
  jq --arg role "$role" --argjson expiry "$(($(date +%s)+600))" \
    '{identity:.,role:$role,expiresAt:$expiry}' "$name.json" |
    ./agent-id enroll "$db" > "$name.kid"
  jq '{kid:.}' "$name.kid" | ./agent-id status "$db" |
    jq -e --arg role "$role" '.active and .pin.role==$role' >/dev/null
}
enroll issuer authority
enroll worker agent
test "$(stat -c %a "$work")" = 700
for file in issuer.key worker.key "$db"; do
  [[ -f "$file" && ! -L "$file" ]]
  test "$(stat -c %a:%u:%h "$file")" = "600:$(id -u):1"
done
./agent-id audit "$db" > initial.json
jq -e '.count==3' initial.json >/dev/null

jq '.rules[0] | del(.principals)' policy.json > scope.json
jq -n --slurpfile holder worker.json --slurpfile scopes scope.json \
  '{tenant:"demo",audience:"https://report.example",holder:$holder[0],principal:"subject-23",
    mission:"reporting",calls:64,scopes:$scopes,ttl:600}' |
  ./agent-id issue issuer.key did:web:issuer.example > grant.json

# Prepare the 65 real proofs within their 60-second lifetime, even under emulation.
# The workers only prepare inputs. One ordered batch makes the decisions.
jq -c 'range(1;66) as $i | .+{target:("https://report.example/7?part="+($i|tostring)),
  contentType:"application/octet-stream",body:""}' scope.json > operations.jsonl
mapfile -t operations < operations.jsonl
grant=$(<grant.json)
prepare() {
  local i=$1 op=${operations[$1-1]} nonce presentation
  nonce=$(./agent-id challenge "$db" <<< "$op")
  presentation=$(printf '{"chain":[%s],"nonce":%s,"operation":%s}\n' "$grant" "$nonce" "$op" |
    ./agent-id present worker.key did:web:worker.example)
  printf '{"id":"view-%d","presentation":%s,"operation":%s}\n' "$i" "$presentation" "$op" > "item-$i.json"
}
pids=()
for worker in 1 2 3 4; do
  (for ((i=worker; i<=65; i+=4)); do prepare "$i"; done) &
  pids+=("$!")
done
failed=0
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
test "$failed" = 0
jq -s . item-{1..64}.json > batch.json
./agent-id references < batch.json > references.json
jq -e --slurpfile batch batch.json '
  length==64 and map(.id)==($batch[0]|map(.id)) and
  (map(.proofRef)|unique|length)==64 and
  all(.[]; keys==["id","proofRef"] and (.proofRef|test("^[A-Za-z0-9_-]{43}$")))' references.json >/dev/null
./agent-id audit "$db" | cmp - initial.json
./agent-id batch "$db" < batch.json > decisions.json
jq -e --slurpfile expected batch.json '
  length==64 and map(.id)==($expected[0]|map(.id)) and
  all(.[]; .decision.allowed==true and .decision.reason=="allow") and
  (map(.decision.actor.operation)|unique|length)==64 and
  (map(.decision.receipt.event.id)|unique|length)==64' decisions.json >/dev/null
echo 'PASS 64 distinct signed operations, 64 ordered independent allows, 64 unique receipt IDs'
jq -e --slurpfile refs references.json '
  map({id,proofRef:.decision.receipt.event.refs[0]})==$refs[0]' decisions.json >/dev/null
echo 'PASS 64 pre-submission references matched all 64 allow receipts in order'

jq 'del(.id)' item-65.json > next.json
code=0
./agent-id authorize "$db" < next.json > denied.json || code=$?
test "$code" = 1
jq -e '.allowed==false and .reason=="exhausted"' denied.json >/dev/null

# Initialization + two enrollments + 64 allows + the final denial.
./agent-id audit-from "$db" < initial.json > final.json
jq -e '.count==68' final.json >/dev/null
printf '%s\n' '{"after":0,"limit":100}' | ./agent-id history "$db" > receipts.json
jq -e --slurpfile results decisions.json '
  length==68 and map(.event.seq)==[range(1;69)] and
  map(.event.kind)==(["init","enroll","enroll"] + [range(64)|"allow"] + ["deny"]) and
  (.[3:67]|map(.event.id))==($results[0]|map(.decision.receipt.event.id)) and
  all(.[]; keys==["event","hash"] and
    (.event|keys)==["atTime","id","kind","policy","previous","reason","refs","seq"] and
    all(.event.refs[]; test("^[A-Za-z0-9_-]{43}$")))' receipts.json >/dev/null
echo 'PASS exhaustion on request 65, earlier checkpoint verified, 68 ordered audit events'

# Failure is all-or-nothing, including a bad entry after a valid prefix.
reject_map() {
  local status=0
  ./agent-id references > unexpected.json 2> diagnostic || status=$?
  [[ $status == 2 && ! -s unexpected.json && -s diagnostic ]]
}
jq -s . item-{1..65}.json | reject_map
jq '.[63].presentation.proof = "invalid"' batch.json | reject_map
jq '.[63].id = .[0].id' batch.json | reject_map
jq '.[63].presentation.proof = .[0].presentation.proof' batch.json | reject_map
jq '.[63].extra = 1' batch.json | reject_map
./agent-id audit "$db" | cmp - final.json
echo 'PASS oversized, malformed and ambiguous inputs produced no partial reference list'
