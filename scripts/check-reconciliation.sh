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
 "rules":[{"action":"book","resource":"slot:7","method":"POST","approver":"did:web:reviewer.example"}]}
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
enroll reviewer approver
jq '.rules | map(del(.approver))' policy.json > scopes.json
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

prepare_request() {
  local booking=$1 operation="gate/$1.operation" request="gate/$1.request"
  jq -ncj --arg booking "$booking" '{booking:$booking}' | base64url |
    jq -Rs --slurpfile scopes scopes.json \
      '$scopes[0][0] + {target:"https://booking.example/slots/7",
        contentType:"application/json",body:.}' > "$operation"
  "$bin" challenge "$db" < "$operation" > gate/nonce.json
  jq -s '{chain:[.[0]],nonce:.[1],operation:.[2]}' gate/grant.json gate/nonce.json "$operation" |
    "$bin" present gate/worker.key did:web:worker.example > gate/presentation.json
  # Simulate the separate reviewer on each disposable proposal.
  local proposal="gate/$booking.proposal"
  jq -s '{presentation:.[0],operation:.[1]}' gate/presentation.json "$operation" > "$proposal"
  "$bin" preview "$db" < "$proposal" > "gate/$booking.preview"
  jq -e '.actor.approver == "did:web:reviewer.example"' "gate/$booking.preview" >/dev/null
  "$bin" approve gate/reviewer.key did:web:reviewer.example < "$proposal" > gate/approved.json
  jq -s '{presentation:.[0],operation:.[1]}' gate/approved.json "$operation" > "$request"
}

# One earlier decision was received normally. The booking file is both the
# local business effect and its idempotency record. Publish it once, atomically.
prepare_request booking-101
jq '[. + {id:"initial"}]' gate/booking-101.request | "$bin" references > pending/initial-references.json
jq -er '.[0].proofRef' pending/initial-references.json > pending/booking-101.ref
sync pending/booking-101.ref
sync pending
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
  gate/booking-102.request gate/booking-103.request > ready-batch.json
jq -e 'all(.[]; .presentation.approval | type == "string" and length > 0)' ready-batch.json >/dev/null
# Extract exactly the named published blocks, keeping preparation and recovery separate.
extract_guide() {
  local name=$1 output=$2
  awk -v begin="<!-- kya-$name:start -->" -v end="<!-- kya-$name:end -->" '
    $0 == begin {section=1; starts++; next}
    $0 == end {section=0; ends++; next}
    section && $0 == "```bash" {copy=1; blocks++; next}
    section && $0 == "```" {copy=0; next}
    section && copy {print}
    END {if (starts != 1 || ends != 1 || blocks != 1 || section || copy) exit 1}
  ' "$guide" > "$output"
  test -s "$output"
  bash -n "$output"
}
extract_guide presubmit prepare.sh
extract_guide recovery operator.sh
# Business keys deliberately differ from item IDs, and sidecar order is reversed.
printf '%s\n' '[{"id":"line-b","businessKey":"booking-103"},{"id":"line-a","businessKey":"booking-102"}]' > business-keys.json
jq '.[0:1]' business-keys.json > missing-key.json
jq '.[1].id = "other-line"' business-keys.json > wrong-key.json
jq '.[1].id = .[0].id' business-keys.json > duplicate-key.json
run_prepare() {
  WEBMCP_AGENT_ID="$bin" ready="$PWD/ready-batch.json" business_keys="$1" bash prepare.sh
}
"$bin" audit "$db" > before-prepare.json
for invalid in missing-key wrong-key duplicate-key; do
  if run_prepare "$PWD/$invalid.json" > failed-prepare.out 2> failed-prepare.err; then
    echo 'Preparation accepted an invalid business-key map.' >&2
    exit 1
  fi
  test ! -s failed-prepare.out
  incomplete_prepare=$(sed -n 's/^Incomplete submission preparation in //p' failed-prepare.err)
  [[ $incomplete_prepare == "$PWD"/submission.* && -d $incomplete_prepare &&
     ! -e $incomplete_prepare/submitted.json ]]
done
"$bin" audit "$db" > after-failed-prepare.json
cmp before-prepare.json after-failed-prepare.json
prepared=$(run_prepare "$PWD/business-keys.json")
cmp ready-batch.json "$prepared/batch.json"
jq -e --slurpfile a gate/booking-102.preview --slurpfile b gate/booking-103.preview \
  'map(.proofRef) == [$a[0].proofRef,$b[0].proofRef]' "$prepared/references.json" >/dev/null
echo 'PASS both approved references matched their preapproval proposals'
jq -e --slurpfile refs "$prepared/references.json" '
  map(.businessKey) == ["booking-102","booking-103"] and
  map(.proofRef) == ($refs[0] | map(.proofRef)) and
  ($refs[0] | map(.id)) == ["line-a","line-b"]
' "$prepared/submitted.json" > /dev/null
jq -er '.[0].proofRef' "$prepared/submitted.json" > pending/booking-102.ref
jq -er '.[1].proofRef' "$prepared/submitted.json" > pending/booking-103.ref
"$bin" audit "$db" > after-prepare.json
cmp before-prepare.json after-prepare.json
echo 'PASS preparation rejected missing, mismatched and repeated IDs without publishing or changing the ledger'
echo 'PASS published preparation joined shuffled business keys to the exact ready batch'
"$bin" batch "$db" < "$prepared/batch.json" > /dev/null

# The exhausted item still has a live challenge and a readable allowance.
"$bin" preview "$db" < gate/booking-103.proposal > before-preview.json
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
"$bin" preview "$db" < gate/booking-103.proposal > after-preview.json
jq -e --slurpfile before before-preview.json \
  'del(.observedAt) == ($before[0] | del(.observedAt))' after-preview.json > /dev/null
echo 'PASS reservation lookup matched verified history and preserved the audit, allowance and live challenge'

# Feed the saved file directly to the published recovery procedure.
direct=$(WEBMCP_AGENT_ID="$bin" db="$db" anchor="$PWD/protected/prior.json" \
  submitted="$prepared/submitted.json" bash operator.sh)
jq -e --slurpfile verified reservations.json '
  .head == $verified[0].head and
  .bookings == [($verified[0].results[1] | del(.proofRef) + {businessKey:"booking-102"}),
                ($verified[0].results[0] | del(.proofRef) + {businessKey:"booking-103"})] and
  (.bookings | map(.status)) == ["matching_allow","no_matching_allow_through_head"]
' "$direct/booking-status.json" >/dev/null
echo 'PASS the saved submission map recovered the right bookings after the batch response was lost'

# Also check a combined report with earlier work and a different business order.
jq --slurpfile batch "$prepared/submitted.json" --rawfile first pending/booking-101.ref '
  [$batch[0][1], $batch[0][0], {businessKey:"booking-101",proofRef:($first | rtrimstr("\n"))}]
' policy.json > submitted.json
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
