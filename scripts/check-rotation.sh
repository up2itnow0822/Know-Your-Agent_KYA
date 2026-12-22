#!/usr/bin/env bash
# Rehearse a worker key rotation with one surviving parent grant.
set +x
set -euo pipefail
umask 077

if [[ $# -gt 1 ]]; then
  echo 'Usage: bash scripts/check-rotation.sh [PATH_TO_AGENT_ID]' >&2
  exit 2
fi
bin=$(realpath -e -- "${1:-.lake/release/agent-id}")
work=$(realpath -e -- "$(mktemp -d)")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
db="$PWD/gate.sqlite"

cat > policy.json <<'JSON'
{"tenant":"billing","audience":"https://invoices.example","version":"r1",
 "authority":"did:web:issuer.example",
 "rules":[{"action":"invoice.reserve","resource":"invoice:42","method":"POST",
           "principals":["account-7"],"approver":"did:web:reviewer.example",
           "maxCharge":{"currency":"USD","minor":500}}]}
JSON
"$bin" init "$db" < policy.json > /dev/null
jq '[.rules[0] | {action,resource,method}]' policy.json > scopes.json

enroll() {
  local key=$1 did=$2 role=$3
  "$bin" keygen "$key.key" "$did" > "$key.identity"
  jq --arg role "$role" --argjson expiry "$(($(date +%s) + 600))" \
    '{identity:.,role:$role,expiresAt:$expiry}' "$key.identity" |
    "$bin" enroll "$db" > "$key.kid"
}

enroll issuer did:web:issuer.example authority
enroll planner did:web:planner.example agent
enroll old did:web:worker.example agent
enroll sibling did:web:sibling.example agent
enroll reviewer did:web:reviewer.example approver
jq -n --slurpfile holder planner.identity --slurpfile scopes scopes.json \
  '{tenant:"billing",audience:"https://invoices.example",principal:"account-7",
    mission:"order-17",holder:$holder[0],scopes:$scopes[0],calls:4,
    budget:{currency:"USD",minor:700},depth:1,ttl:300}' |
  "$bin" issue issuer.key did:web:issuer.example > parent.grant

delegate() {
  local key=$1 calls=$2 budget=$3
  jq -n --slurpfile parent parent.grant --slurpfile holder "$key.identity" \
    --slurpfile scopes scopes.json --argjson calls "$calls" --argjson minor "$budget" \
    '{parent:$parent[0],terms:{holder:$holder[0],scopes:$scopes[0],calls:$calls,
      budget:{currency:"USD",minor:$minor}}}' |
    "$bin" delegate planner.key did:web:planner.example > "$key.grant"
}

inspect_chain() {
  jq -s '{chain:.}' parent.grant "$@" | "$bin" inspect "$db"
}

reject_inspection() {
  local status=0
  "$bin" inspect "$db" > invalid.out 2> invalid.err || status=$?
  [[ $status == 2 && ! -s invalid.out && -s invalid.err ]]
}

approve_request() {
  local label=$1 key=$2 did=$3 revision=$4 minor=$5
  jq -n --slurpfile scopes scopes.json --arg revision "$revision" --argjson minor "$minor" \
    '$scopes[0][0] + {target:("https://invoices.example/42?revision=" + $revision),
      contentType:"application/json",body:"eyJpbnZvaWNlIjo0Mn0",charge:{currency:"USD",minor:$minor}}' > operation.json
  "$bin" challenge "$db" < operation.json > nonce.json
  jq -s '{chain:.[0:2],nonce:.[2],operation:.[3]}' parent.grant "$key.grant" nonce.json operation.json |
    "$bin" present "$key.key" "$did" > presentation.json
  jq -s '{presentation:.[0],operation:.[1]}' presentation.json operation.json > proposal.json
  "$bin" preview "$db" < proposal.json |
    jq -e --arg did "$did" '.actor.agent == $did and .actor.approver == "did:web:reviewer.example"
      and all(.balances[]; .callsShortfall == 0 and .budget.shortfallMinor == 0)' > /dev/null
  # Simulate an independent reviewer approving the exact synthetic operation.
  "$bin" approve reviewer.key did:web:reviewer.example < proposal.json > approved.json
  jq -s '{presentation:.[0],operation:.[1]}' approved.json operation.json > "$label.request"
}

require_withdrawn() {
  local label=$1 status=0
  "$bin" authorize "$db" < "$label.request" > decision.json || status=$?
  [[ $status == 1 ]]
  jq -e '.allowed == false and .reason == "withdrawn"' decision.json > /dev/null
}

delegate old 2 600
delegate sibling 2 500
approve_request first old did:web:worker.example 1 400
"$bin" authorize "$db" < first.request | jq -e '.allowed == true' > /dev/null
approve_request second sibling did:web:sibling.example 2 200
"$bin" authorize "$db" < second.request | jq -e '.allowed == true' > /dev/null

"$bin" audit "$db" > before-inspect.json
printf '%s\n' '{"chain":[]}' | reject_inspection
jq -s '{chain:.,approval:"unexpected"}' parent.grant old.grant | reject_inspection
jq -s '{chain:.}' old.grant | reject_inspection
jq -s '{chain:.}' parent.grant old.grant sibling.grant | reject_inspection
inspect_chain > parent.json
inspect_chain old.grant > old-before.json
inspect_chain sibling.grant > sibling.json
jq -e --slurpfile issuer issuer.kid '
  .authority == "did:web:issuer.example" and .authorityKeyId == $issuer[0]
  and .principal == "account-7" and .mission == "order-17"
  and .observedAt > 0 and .stops == [] and (.grants | length) == 1
  and (keys == ["authority","authorityKeyId","grants","mission","observedAt","principal","stops"])
  and (.grants[0] | .holder == "did:web:planner.example" and .callsRemaining == 2
    and .budget == {currency:"USD",remainingMinor:100})' parent.json > /dev/null
jq -e --slurpfile parent parent.json --slurpfile sibling sibling.json '
  .stops == [] and $sibling[0].stops == [] and .grants[0] == $parent[0].grants[0]
  and $sibling[0].grants[0] == .grants[0]
  and (.grants[1] | .callsRemaining == 1 and .budget.remainingMinor == 200)
  and ($sibling[0].grants[1] | .callsRemaining == 1 and .budget.remainingMinor == 300)' old-before.json > /dev/null
"$bin" audit "$db" > after-inspect.json
cmp before-inspect.json after-inspect.json
echo 'PASS incomplete or invalid inspection inputs returned no data'
echo 'PASS two workers reserved USD 6.00 from one USD 7.00 parent with USD 1.00 left'

approve_request old-queued old did:web:worker.example 3 100
enroll replacement did:web:worker.example agent
jq '{kid:.}' replacement.kid | "$bin" status "$db" | jq -e '.active == true' > /dev/null
jq '{kind:"retire",value:.}' old.kid | "$bin" withdraw "$db" > /dev/null
require_withdrawn old-queued
"$bin" audit "$db" > before-inspect.json
inspect_chain > parent-after.json
inspect_chain old.grant > old-after.json
jq -e --slurpfile parent parent.json '.grants == $parent[0].grants and .stops == []' parent-after.json > /dev/null
# Reconcile after retirement, when the old key can no longer spend.
jq -e --slurpfile oldKey old.kid '
  .stops == [{kind:"retire",value:$oldKey[0],fromGrant:.grants[1].grantRef}]
  and all(.grants[]; .budget.currency == "USD")' old-after.json > /dev/null
calls=$(jq -er '[.grants[].callsRemaining] | min | select(. > 0)' old-after.json)
minor=$(jq -er '[.grants[].budget.remainingMinor] | min | select(. > 0)' old-after.json)
delegate replacement "$calls" "$minor"
inspect_chain replacement.grant > replacement.json
jq -e --slurpfile oldKey old.kid --slurpfile replacementKey replacement.kid \
  --slurpfile before old-before.json --slurpfile replacement replacement.json '
  .grants == $before[0].grants and .grants[0] == $replacement[0].grants[0]
  and (.grants[1] as $old | $replacement[0].grants[1] as $new |
    $old.holder == $new.holder and $old.holderKeyId == $oldKey[0]
    and $new.holderKeyId == $replacementKey[0] and $old.holderKeyId != $new.holderKeyId
    and $old.grantRef != $new.grantRef and $new.callsRemaining == 1
    and $new.budget == {currency:"USD",remainingMinor:100}
    and .stops == [{kind:"retire",value:$oldKey[0],fromGrant:$old.grantRef}])
  and $replacement[0].stops == []' old-after.json > /dev/null
"$bin" audit "$db" > after-inspect.json
cmp before-inspect.json after-inspect.json
echo 'PASS retirement stopped the old approved request and the replacement shares the unchanged parent'

approve_request replacement-queued replacement did:web:worker.example 3 100
jq -n '{kind:"cancel",value:"order-17"}' | "$bin" withdraw "$db" > /dev/null
"$bin" audit "$db" > before-inspect.json
inspect_chain replacement.grant > cancelled.json
jq -e --slurpfile replacement replacement.json '
  .grants == $replacement[0].grants
  and .stops == [{kind:"cancel",value:"order-17",fromGrant:.grants[0].grantRef}]' cancelled.json > /dev/null
jq '{kid:.}' replacement.kid | "$bin" status "$db" | jq -e '.active == true' > /dev/null
"$bin" audit "$db" > after-inspect.json
cmp before-inspect.json after-inspect.json
require_withdrawn replacement-queued
echo 'PASS the key stayed active, but mission cancellation stopped the approved replacement request'
echo 'PASS grant inspections preserved the audit head'
