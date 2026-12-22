#!/usr/bin/env bash
# Exercise recovery without passing compact tokens or request bodies in arguments.
set +x
set -euo pipefail
umask 077

if [[ $# != 1 ]]; then
  echo 'Usage: bash scripts/check-reconciliation.sh PATH_TO_AGENT_ID' >&2
  exit 2
fi
bin=$(realpath -e -- "$1")
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
work=$(realpath -e -- "$work")
cd "$work"
mkdir gate protected pending bookings
sync .
db="$PWD/gate/decisions.sqlite"

cat > policy.json <<'JSON'
{"tenant":"demo","audience":"https://booking.example","version":"r1",
 "authority":"did:web:issuer.example",
 "rules":[{"action":"book","resource":"slot:7","method":"POST"}]}
JSON
"$bin" init "$db" < policy.json > /dev/null
enroll() {
  local name=$1 role=$2
  "$bin" keygen "gate/$name.key" "did:web:$name.example" |
    jq --arg role "$role" --argjson expiry "$(($(date +%s) + 600))" \
      '{identity:.,role:$role,expiresAt:$expiry}' > "gate/$name.pin"
  "$bin" enroll "$db" < "gate/$name.pin" > /dev/null
}
enroll issuer authority
enroll worker agent
jq '.rules' policy.json > scopes.json
jq -n --slurpfile worker gate/worker.pin --slurpfile scopes scopes.json \
  '{tenant:"demo",audience:"https://booking.example",principal:"account-9",
    mission:"booking-17",holder:$worker[0].identity,scopes:$scopes[0],calls:2,ttl:300}' |
  "$bin" issue gate/issuer.key did:web:issuer.example > gate/grant.json

# In service, store this earlier checkpoint independently of the gate.
"$bin" audit "$db" > protected/prior.json
sync protected/prior.json
sync protected

base64url() {
  base64 -w0 | tr '+/' '-_' | tr -d '='
}

proof_ref() {
  local digest i
  digest=$(jq -ej '.presentation.proof | select(type == "string")' "$1" | sha256sum)
  digest=${digest%% *}
  # Convert sha256sum's hex output to 32 raw bytes before encoding it.
  for ((i=0; i<64; i+=2)); do
    printf '%b' "\\x${digest:i:2}"
  done | base64url
  printf '\n'
}

prepare_request() {
  local booking=$1 operation="gate/$1.operation" request="gate/$1.request"
  jq -ncj --arg booking "$booking" '{booking:$booking}' | base64url |
    jq -Rs --slurpfile scopes scopes.json \
      '$scopes[0][0] + {target:"https://booking.example/slots/7",
        contentType:"application/json",body:.}' > "$operation"
  "$bin" challenge "$db" < "$operation" > gate/nonce.json
  jq -s '{chain:[.[0]],nonce:.[1],operation:.[2]}' gate/grant.json gate/nonce.json "$operation" |
    "$bin" present gate/worker.key did:web:worker.example > gate/presentation.json
  jq -s '{presentation:.[0],operation:.[1]}' gate/presentation.json "$operation" > "$request"
  # Preserve the business key to proof reference mapping before submitting the request.
  proof_ref "$request" > "pending/$booking.ref"
  sync "pending/$booking.ref"
  sync pending
}

# One earlier decision was received normally. The booking file is both the
# local business effect and its idempotency record. Publish it once, atomically.
prepare_request booking-101
"$bin" authorize "$db" < gate/booking-101.request > gate/received.json
receipt_id=$(jq -er 'select(.allowed == true) | .receipt.event.id | strings | select(length > 0)' gate/received.json)
jq -n --arg booking booking-101 --arg receipt "$receipt_id" \
  '{businessKey:$booking,receiptId:$receipt,state:"committed"}' > bookings/.staged
sync bookings/.staged
ln -T -- bookings/.staged bookings/booking-101.json
rm -- bookings/.staged
sync bookings

# Lose a real two-item batch response. It has only one remaining call to reserve.
prepare_request booking-102
prepare_request booking-103
jq -s '[.[0] + {id:"line-a"}, .[1] + {id:"line-b"}]' \
  gate/booking-102.request gate/booking-103.request | "$bin" batch "$db" > /dev/null

# The demo has exclusive use of this ledger. Keep the history quiescent between
# verifying the head and scanning it. Deliberately use pages of at most two.
"$bin" audit-from "$db" < protected/prior.json > verified.json
after=$(jq -er '.count' protected/prior.json)
head=$(jq -er '.count' verified.json)
test "$head" = "$((after + 3))"
jq -Rn '[inputs]' pending/*.ref > proof-refs.json
: > matching-allows.jsonl
while ((after < head)); do
  limit=$((head - after < 2 ? head - after : 2))
  jq -n --argjson after "$after" --argjson limit "$limit" '{$after,$limit}' |
    "$bin" history "$db" > page.json
  jq -e --argjson after "$after" --argjson limit "$limit" \
    'map(.event.seq) == [range($after + 1; $after + $limit + 1)]' page.json > /dev/null
  jq -c --slurpfile refs proof-refs.json '
    .[].event | select(.kind == "allow" and (.refs[0] as $proof | $refs[0] | index($proof))) |
    {proofRef:.refs[0],receiptId:.id}' page.json >> matching-allows.jsonl
  after=$((after + limit))
done
jq -e --slurpfile verified verified.json '
  .[-1] | .hash == $verified[0].checkpoint and .event.kind == "deny" and .event.reason == "exhausted"
' page.json > /dev/null
echo 'PASS verified the earlier checkpoint and paged through the verified head'

find_allow() {
  jq -rs --arg proof "$(<"pending/$1.ref")" '
    map(select(.proofRef == $proof)) |
    if length > 1 then error("multiple allow receipts for one proof") else .[0].receiptId // "" end
  ' matching-allows.jsonl
}

committed=$(find_allow booking-101)
test -n "$committed"
jq -e --arg receipt "$committed" '
  .businessKey == "booking-101" and .receiptId == $receipt and .state == "committed"
' bookings/booking-101.json > /dev/null
echo 'PASS matched the allow receipt to the committed booking-101 record'

pending=$(find_allow booking-102)
test -n "$pending"
test ! -e bookings/booking-102.json
echo 'PASS found the booking-102 reservation with downstream outcome unknown'

missing=$(find_allow booking-103)
test -z "$missing"
test ! -e bookings/booking-103.json
echo 'PASS found no matching allow for booking-103 in the verified history'
echo 'PASS left both affected bookings paused without resubmitting or executing them'
