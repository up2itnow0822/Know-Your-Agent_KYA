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
guide=$(realpath -e -- "$(dirname -- "$0")/../docs/reconciliation.md")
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
  '{businessKey:$booking,slot:"slot:7",receiptId:$receipt,state:"committed"}' > bookings/.staged
sync bookings/.staged
ln -T -- bookings/.staged bookings/booking-101.json
rm -- bookings/.staged
sync bookings

# Lose a real two-item batch response. It has only one remaining call to reserve.
prepare_request booking-102
prepare_request booking-103
jq -s '[.[0] + {id:"line-a"}, .[1] + {id:"line-b"}]' \
  gate/booking-102.request gate/booking-103.request | "$bin" batch "$db" > /dev/null

# The exhausted item still has a live challenge and a readable allowance.
"$bin" preview "$db" < gate/booking-103.request > before-preview.json
jq -e '.balances[0].callsRemaining == 0' before-preview.json > /dev/null

# Make request order differ from receipt order, with the missing item first.
jq -Rn '[inputs]' pending/booking-103.ref pending/booking-102.ref pending/booking-101.ref > proof-refs.json
jq -n --slurpfile anchor protected/prior.json --slurpfile refs proof-refs.json \
  '{anchor:$anchor[0],proofRefs:$refs[0]}' > lookup-input.json
"$bin" reservations "$db" < lookup-input.json > reservations.json

# The demo has exclusive use of this ledger. Keep the history quiescent between
# verifying the head and scanning it. Deliberately use pages of at most two.
"$bin" audit-from "$db" < protected/prior.json > verified.json
after=$(jq -er '.count' protected/prior.json)
head=$(jq -er '.count' verified.json)
test "$head" = "$((after + 3))"
: > matching-allows.jsonl
while ((after < head)); do
  limit=$((head - after < 2 ? head - after : 2))
  jq -n --argjson after "$after" --argjson limit "$limit" '{$after,$limit}' |
    "$bin" history "$db" > page.json
  jq -e --argjson after "$after" --argjson limit "$limit" \
    'map(.event.seq) == [range($after + 1; $after + $limit + 1)]' page.json > /dev/null
  jq -c --slurpfile refs proof-refs.json '
    .[].event | select(.kind == "allow" and (.refs[0] as $proof | $refs[0] | index($proof))) |
    {proofRef:.refs[0],decisionId:.id,sequence:.seq}' page.json >> matching-allows.jsonl
  after=$((after + limit))
done
jq -e --slurpfile verified verified.json '
  .[-1] | .hash == $verified[0].checkpoint and .event.kind == "deny" and .event.reason == "exhausted"
' page.json > /dev/null
echo 'PASS verified the earlier checkpoint and paged through the verified head'

jq -e --slurpfile head verified.json --slurpfile refs proof-refs.json \
  --slurpfile matches matching-allows.jsonl '
  . == {head:$head[0],results:[
    $refs[0][] as $ref | ($matches | map(select(.proofRef == $ref))) as $allows |
    if ($allows | length) > 1 then error("multiple allow receipts for one proof")
    elif ($allows | length) == 1 then $allows[0] + {status:"matching_allow"}
    else {proofRef:$ref,status:"no_matching_allow_through_head"} end
  ]} and (.results | map(.status) == ["no_matching_allow_through_head","matching_allow","matching_allow"])
' reservations.json > /dev/null

# A checkpoint after both allows still requires searching from genesis.
jq --slurpfile head verified.json '.anchor = $head[0]' lookup-input.json |
  "$bin" reservations "$db" > later-anchor.json
jq -e --slurpfile report reservations.json '. == $report[0]' later-anchor.json > /dev/null

reject_lookup() {
  local status=0
  "$bin" reservations "$db" > rejected.out 2> rejected.err || status=$?
  [[ $status == 2 && ! -s rejected.out ]]
}
jq '.proofRefs = ["invalid"]' lookup-input.json | reject_lookup
jq '.proofRefs = []' lookup-input.json | reject_lookup
jq '.proofRefs = [.proofRefs[0],.proofRefs[0]]' lookup-input.json | reject_lookup
jq --slurpfile head verified.json '.anchor.checkpoint = $head[0].checkpoint' lookup-input.json | reject_lookup

"$bin" audit "$db" > after-lookups.json
cmp verified.json after-lookups.json
"$bin" preview "$db" < gate/booking-103.request > after-preview.json
jq -e --slurpfile before before-preview.json \
  'del(.observedAt) == ($before[0] | del(.observedAt))' after-preview.json > /dev/null
echo 'PASS reservation lookup matched verified history and preserved the audit, allowance and live challenge'

# Use the guide as written and check its private report against the independent lookup.
awk '/^```bash$/ {copy=1; next} /^```$/ {copy=0} copy' "$guide" > operator.sh
test -s operator.sh
jq -n --slurpfile refs proof-refs.json '[range(0;3) as $i |
  {businessKey:("booking-" + (103 - $i | tostring)),proofRef:$refs[0][$i]}]' > submitted.json
jq '.count = 0' protected/prior.json > invalid-anchor.json
run_guide() {
  WEBMCP_AGENT_ID="$bin" db="$db" anchor="$1" submitted="$PWD/submitted.json" bash operator.sh
}
if run_guide "$PWD/invalid-anchor.json" > failed.out 2> failed.err; then
  echo 'Guide accepted an invalid checkpoint.' >&2
  exit 1
fi
test ! -s failed.out
incomplete=$(sed -n 's/^Incomplete reservation report in //p' failed.err)
[[ $incomplete == "$PWD"/reservations.* && ! -e $incomplete/booking-status.json ]]
cmp invalid-anchor.json "$incomplete/anchor.json"
report=$(run_guide "$PWD/protected/prior.json")
test "$incomplete" != "$report"
cmp protected/prior.json "$report/anchor.json"
cmp reservations.json "$report/reservations.json"
jq -e --slurpfile verified reservations.json '
  .head == $verified[0].head and
  (.bookings | map(.businessKey)) == ["booking-103","booking-102","booking-101"] and
  (.bookings | map(del(.businessKey))) == ($verified[0].results | map(del(.proofRef)))
' "$report/booking-status.json" > /dev/null
echo 'PASS published incident guide mapped each decision to its booking without displaying proof references'
echo 'PASS failed lookup identified its private directory and a fresh report preserved its own checkpoint'

committed=$(jq -er '.results[2].decisionId' reservations.json)
jq -e --arg receipt "$committed" '
  .businessKey == "booking-101" and .slot == "slot:7" and
  .receiptId == $receipt and .state == "committed"
' bookings/booking-101.json > /dev/null
echo 'PASS matched the allow receipt to the committed booking-101 record'

test ! -e bookings/booking-102.json
echo 'PASS found the booking-102 reservation with downstream outcome unknown'

test ! -e bookings/booking-103.json
echo 'PASS found no matching allow for booking-103 in the verified history'
echo 'PASS left both affected bookings paused without resubmitting or executing them'
