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

# A distinct operation and challenge for each entry isolate exhaustion from reuse.
for ((i=1; i<=65; i++)); do
  jq --arg url "https://report.example/7?part=$i" \
    '.+{target:$url,contentType:"application/octet-stream",body:""}' scope.json > operation.json
  ./agent-id challenge "$db" < operation.json > challenge.json
  jq -s '{chain:.[0:1],nonce:.[1],operation:.[2]}' grant.json challenge.json operation.json |
    ./agent-id present worker.key did:web:worker.example > presentation.json
  jq -cs --arg id "view-$i" '{id:$id,presentation:.[0],operation:.[1]}' \
    presentation.json operation.json >> items.jsonl
done
jq -s '.[0:64]' items.jsonl > batch.json
./agent-id batch "$db" < batch.json > decisions.json
jq -e --slurpfile expected batch.json '
  length==64 and map(.id)==($expected[0]|map(.id)) and
  all(.[]; .decision.allowed==true and .decision.reason=="allow") and
  (map(.decision.actor.operation)|unique|length)==64 and
  (map(.decision.receipt.event.id)|unique|length)==64' decisions.json >/dev/null
echo 'PASS 64 distinct signed operations, 64 ordered independent allows, 64 unique receipt IDs'

jq -s '.[64] | del(.id)' items.jsonl > next.json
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
