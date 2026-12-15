#!/usr/bin/env bash
# Local integration check. No external service or payment is involved.
set -euo pipefail
umask 077
bin=${1:-.lake/build/bin/agent-id}
bin=$(realpath "$bin")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
db="$work/gate.sqlite"
"$bin" doctor
cat > policy.json <<'JSON'
{"tenant":"ops","audience":"https://files.example","authority":"did:web:issuer.example",
"version":"r1","rules":[{"action":"read","resource":"file:7","method":"GET","principals":["u7"]}]}
JSON
"$bin" init "$db" < policy.json >/dev/null
for role in authority agent; do
  name=worker
  if [[ "$role" == authority ]]; then name=issuer; fi
  "$bin" keygen "$name.key" "did:web:$name.example" > "$name.json"
  jq --arg role "$role" --argjson expires "$(($(date +%s)+600))" \
    '{identity:., role:$role,expiresAt:$expires}' "$name.json" |
    "$bin" enroll "$db" >/dev/null
done
"$bin" audit "$db" > origin.json
jq '.rules[0] | del(.principals)' policy.json > scope.json
jq '. + {target:"https://files.example/7?version=1",contentType:"application/octet-stream",body:""}' \
  scope.json > operation.json

# Different root grants prevent one trial from spending the other's allowance.
n=12
for mode in single batch; do
  jq -n --slurpfile holder worker.json --slurpfile scopes scope.json --arg mode "$mode" --argjson n "$n" \
    '{tenant:"ops",audience:"https://files.example",holder:$holder[0],principal:"u7",
      mission:$mode,calls:$n,scopes:$scopes,ttl:300}' |
    "$bin" issue issuer.key did:web:issuer.example > grant.json
  for i in $(seq 1 $((n+1))); do
    "$bin" challenge "$db" < operation.json > nonce.json
    jq -s '{chain:.[0:1],nonce:.[1],operation:.[2]}' grant.json nonce.json operation.json |
      "$bin" present worker.key did:web:worker.example > proof.json
    jq -s '{presentation:.[0],operation:.[1]}' proof.json operation.json > "$i.json"
  done
  if [[ "$mode" == single ]]; then
    start=$(date +%s%N)
    for ((i=1; i<=n; i++)); do "$bin" authorize "$db" < "$i.json" > "decision-$i.json"; done
    single=$(( ($(date +%s%N) - start) / 1000 ))
    jq -se 'length==12 and all(.[]; .allowed and .reason=="allow")' decision-*.json >/dev/null
  else
    for i in $(seq 1 "$n"); do jq -c --arg id "request-$i" '. + {id:$id}' "$i.json"; done |
      jq -s . > requests.json
    # An invalid envelope must not charge even its first valid member.
    jq '.[1].id=.[0].id' requests.json > duplicate.json
    code=0
    "$bin" batch "$db" < duplicate.json >/dev/null 2>&1 || code=$?
    test "$code" = 2
    start=$(date +%s%N)
    "$bin" batch "$db" < requests.json > batch.json
    batch=$(( ($(date +%s%N) - start) / 1000 ))
    jq -e --slurpfile submitted requests.json \
      'length==12 and map(.id)==($submitted[0]|map(.id)) and all(.[]; .decision.allowed and .decision.reason=="allow")' \
      batch.json >/dev/null
  fi
  code=0
  "$bin" authorize "$db" < 13.json > limit.json || code=$?
  test "$code" = 1
  jq -e '.allowed==false and .reason=="exhausted"' limit.json >/dev/null
done
printf 'PASS 12 separate decisions (%s us total), 12 batched (%s us total), two independent exhausted grants\n' "$single" "$batch"
"$bin" audit-from "$db" < origin.json > latest.json
jq -e '.count==29' latest.json >/dev/null
# Move the closed database offline and exercise only the restored copy.
test ! -e "$db-journal"
test ! -e "$db-wal"
mkdir -m 700 offline restored
mv "$db" offline/gate.sqlite
db="$work/restored/gate.sqlite"
cp -p offline/gate.sqlite "$db"
"$bin" audit "$db" "$(jq -r .checkpoint latest.json)" >/dev/null
check_denial() {
  local code=0
  "$bin" authorize "$db" < "$1" > refused.json || code=$?
  test "$code" = 1
  jq -e --arg reason "$2" '.allowed==false and .reason==$reason' refused.json >/dev/null
}
check_denial 1.json challenge
check_denial 13.json exhausted
printf '%s\n' '{"kind":"cancel","value":"batch"}' | "$bin" withdraw "$db" >/dev/null
check_denial 13.json withdrawn
"$bin" audit-from "$db" < latest.json > final.json
jq -e '.count==33' final.json >/dev/null
printf 'PASS exact restore, one-use proof, allowance, cancellation and extended checkpoint across 33 events\n'
