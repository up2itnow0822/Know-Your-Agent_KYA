# Reconcile a lost authorization response

Pause affected operations when an `authorize` or `batch` response is lost or unreadable. An allow can commit before the caller receives a decision. It consumes the challenge and grant capacity. The tool's own durable records determine whether a business effect committed.

## Run the Linux walkthrough

Use the [native executable and its runtime libraries](native.md#run-the-native-binary), Bash, jq and GNU coreutils on a local filesystem. From the extracted native archive run this command.

```sh
bash scripts/check-reconciliation.sh ./agent-id
```

From a source checkout run `make build` and pass `.lake/build/bin/agent-id` instead. Use disposable data only. The script creates and removes a private temporary directory, keeps raw proofs and bodies out of logs, and makes no external calls. Its directories model a gate ledger, a separately protected checkpoint and a downstream booking store. In a deployment, protect the checkpoint independently of the gate host and its backups.

The issuer grants two calls. A disposable reviewer signs each proposal. The service uses the first call for `booking-101` and checks the synchronous allow before committing a local booking file. The file represents both the business effect and its idempotency record. The service publishes it atomically under its business key and syncs it to disk.

With one call left, the service prepares an approved batch for `booking-102` and `booking-103`. It rejects three invalid business-key maps before using the correct entries in reverse order. It saves the proof references by business key, submits the same batch and sends the actual response to `/dev/null`. It uses that saved file directly to recover both results and then checks all three bookings together. No booking is executed from that batch.

| Business key | Verified gate history | Downstream record | Operator disposition |
| --- | --- | --- | --- |
| `booking-101` | Allow for its proof | Committed under the key with the same decision ID | Record the existing result |
| `booking-102` | Allow for its proof | Absent | Capacity was reserved. Keep the effect paused while resolving its outcome |
| `booking-103` | No matching allow through the verified head | Absent | Keep the effect paused |

The script looks up all three saved proof references in one `reservations` call. It checks the results against the audited history using pages of at most two receipts. The final denial records quota exhaustion. A denial receipt has no proof reference to correlate with an individual item after a response is lost.

## Use the procedure on an incident

### Find the submitted requests

Before submitting, durably record the tenant, audience, ledger, stable business idempotency key and proof reference for each request. To derive that reference, hash the exact compact `presentation.proof` bytes with SHA-256, including both periods and excluding JSON quotes or a trailing newline. Encode the 32 hash bytes in unpadded base64url. The batch `id` only correlates the caller's input and its returned result. Use the same business key across attempts for the same intended effect and retain the association with each submitted proof reference. Keep raw proofs and proof references out of logs.

### Save the map before submitting a batch

Use `agent-id references` on the exact ready batch array before submission, including any attached approvals. It reads standard input without opening a ledger and returns only ordered `{id,proofRef}` records. It checks the batch envelope, item IDs and invocation encoding. It does not authenticate a signature, inspect grant contents, verify an approval, compare the operation to its proof or grant permission. The receiving gate still makes those decisions at submission.

A repeated proof could put one reservation under several item IDs. The command rejects the entire list if proofs repeat. Keep work paused and correct the request construction before submitting. Silently discarding duplicates could lose the association with a business item.

The service supplies a separate array such as `[{"id":"line-b","businessKey":"booking-103"},{"id":"line-a","businessKey":"booking-102"}]`. Its order may differ from the batch. The following block requires exactly one mapping per ID and saves the results in batch order. The application must verify that each business key describes its intended effect and enforce idempotency across attempts.

Use a private working directory on a local filesystem. Set `WEBMCP_AGENT_ID`, `ready` and `business_keys` to the absolute paths of the installed executable, the ready batch file and the business-key map. Both input files must be private and complete, with no concurrent writers. The block captures read-only copies and publishes `submitted.json` in a new private directory. The directory also contains raw presentations and operations. Restrict access to the service, keep the payload unchanged through submission and dispose of raw inputs as soon as your retention policy allows. Preserve the durable mapping and its tenant, audience, ledger and protected checkpoint association separately.

<!-- kya-presubmit:start -->
```bash
(
set +x
set -euo pipefail
umask 077
[[ $WEBMCP_AGENT_ID == /* && $ready == /* && $business_keys == /* ]]
prepared=$(mktemp -d "$PWD/submission.XXXXXXXX")
trap 'printf "Incomplete submission preparation in %s\n" "$prepared" >&2' EXIT
cd "$prepared"
cp -- "$ready" batch.json
cp -- "$business_keys" business-keys.json
chmod 400 batch.json business-keys.json
"$WEBMCP_AGENT_ID" references < batch.json > references.json
jq -en --slurpfile batch batch.json --slurpfile mapping business-keys.json \
  --slurpfile refs references.json '
  if ($batch | length) != 1 or ($mapping | length) != 1 or ($refs | length) != 1 then
    error("expected one batch, business-key map and reference result")
  else $batch[0] as $batch | $mapping[0] as $mapping | $refs[0] as $refs |
    if ($mapping | type) != "array" or ($refs | type) != "array" then
      error("expected business-key and reference arrays")
    elif any($mapping[]; (type != "object") or
      (.id | type != "string" or length == 0) or
      (.businessKey | type != "string" or length == 0)) then
      error("invalid business-key map")
    elif any($refs[]; (type != "object") or
      (.id | type != "string") or (.proofRef | type != "string" or length == 0)) then
      error("invalid reference result")
    elif ([$mapping[].id] | unique | length) != ($mapping | length) or
      ([$mapping[].id] | sort) != ([$batch[].id] | sort) or
      [$refs[].id] != [$batch[].id] or
      ([$refs[].proofRef] | unique | length) != ($refs | length) then
      error("IDs must match exactly once and proof references must be distinct")
    else [$refs[] as $ref | $mapping[] | select(.id == $ref.id) |
      {businessKey,proofRef:$ref.proofRef}]
    end
  end
' > submitted.staged.json
chmod 400 references.json submitted.staged.json
sync batch.json business-keys.json references.json submitted.staged.json
mv -- submitted.staged.json submitted.json
sync .
sync ..
printf '%s\n' "$prepared"
trap - EXIT
)
```
<!-- kya-presubmit:end -->

Use the printed directory only on exit 0. A failure after creating the directory identifies it on standard error. Even if a file named `submitted.json` is visible, treat an incomplete attempt as failed and keep the work paused. The host filesystem and service must supply the durability and recovery guarantees.

Save the printed directory as `prepared`. Durably associate `$prepared/submitted.json` with the service's incident records before sending. Submit the same snapshot with `"$WEBMCP_AGENT_ID" batch "$db" < "$prepared/batch.json" > "$prepared/response.json"`. Follow the [batch process contract](native.md#independent-decisions-in-one-process). Check the exit status and every ordered decision before any business effect. For an unreadable or lost response, set `submitted="$prepared/submitted.json"` and use the procedure below. A completed map gives no permission to execute or retry.

### Look up reservations at a verified head

Keep the affected business operations paused. Select an earlier `{count,checkpoint}` independently protected for this tenant, audience and ledger. `agent-id reservations DB` takes `{anchor,proofRefs}` on standard input, with 1–64 distinct proof references. It verifies the checkpoint and full history and finds matching allows in one transaction, including receipts before the checkpoint. Other requests can continue, though they may wait for that transaction to finish. Results cover only the returned head. An older checkpoint establishes continuity through its count. Later events may still be missing after a restore.

Use the installed executable in `WEBMCP_AGENT_ID`. Set the Bash variables `db`, `anchor` and `submitted` to the absolute paths of the private ledger, protected checkpoint file and saved request list. The request list is one JSON array of records with `businessKey` and `proofRef` string fields, selected from the incident records for this ledger. From a private working directory, run the following block. It saves a snapshot of just those fields and prints a new report directory only on success.

<!-- kya-recovery:start -->
```bash
(
set +x
set -euo pipefail
umask 077
[[ $WEBMCP_AGENT_ID == /* && $db == /* && $anchor == /* && $submitted == /* ]]
report=$(mktemp -d "$PWD/reservations.XXXXXXXX")
trap 'printf "Incomplete reservation report in %s\n" "$report" >&2' EXIT
cd "$report"
cp -- "$anchor" anchor.json
jq -es '
  if length == 1 and (.[0] | type == "array" and
    all(.[]; (.businessKey | type == "string" and length > 0) and (.proofRef | type == "string")))
  then .[0] | map({businessKey,proofRef})
  else error("expected one request list") end
' "$submitted" > requests.json
jq -n --slurpfile anchor anchor.json --slurpfile requests requests.json '
  if ($anchor | length) == 1 then
    {anchor:$anchor[0],proofRefs:($requests[0] | map(.proofRef))}
  else error("expected one checkpoint") end
' | "$WEBMCP_AGENT_ID" reservations "$db" > reservations.json

jq -e --slurpfile submitted requests.json '
  $submitted[0] as $requests |
  if ([.results[].proofRef] != [$requests[].proofRef]) then
    error("reservation results do not match the request list")
  else
    {head, bookings:[range(0; $requests | length) as $i |
      .results[$i] | del(.proofRef) + {businessKey:$requests[$i].businessKey}]}
  end
' reservations.json > booking-status.json
printf '%s\n' "$report"
trap - EXIT
)
```
<!-- kya-recovery:end -->

Use the report only if the block exits successfully. The CLI exits 2 with no result on an invalid query, a failed audit or multiple allows for one proof. The shell or jq can also fail. If the block has already created a directory, it identifies that incomplete directory on standard error. Keep the affected work paused and investigate. Rerunning the lookup creates a separate report without resubmitting the work.

The private `anchor.json` records the exact checkpoint used by this report. Keep its original independently protected. On success, `head` contains the verified count and checkpoint. Each result in request order has `proofRef` and `status`. `matching_allow` includes `decisionId` and `sequence` from the receipt. `no_matching_allow_through_head` means the verified ledger contains no matching reservation through that head. Use `booking-status.json` to review results by business key without displaying proof references.

### Check the business result

Query the authoritative downstream store by business idempotency key. Confirm that a committed record describes the exact intended effect and carries the matched decision ID. Preserve an existing committed result. If the record is missing, unreadable or conflicts with the receipt or request, keep the effect paused and resolve the discrepancy with the downstream system. Apply this also when verified history contains no matching allow. A missing record alone never justifies resubmitting a proof, requesting fresh authorization or performing the effect. An audit receipt gives evidence of a prior reservation. Any new execution must go through the normal authorization and business idempotency checks.

### Cross-check or recover with audit and history

For this multi-command procedure, pause event-producing writes. Send the independently protected `{count,checkpoint}` to `agent-id audit-from DB` on standard input and save the returned verified head. Stop on an audit failure. If cross-checking a `reservations` report, require the same head before comparing results.

Use `history DB` with JSON `after` and `limit`. Start `after` at the saved checkpoint count if that checkpoint predates all affected submissions. Otherwise start at zero. Request no more than 1,000 receipts per page and cap the final page at the verified head count. Advance `after` to the last sequence and require contiguous sequences and the verified hash at the head. Match `event.kind == "allow"` and `event.refs[0]` equal to the affected proof reference. Keep the matched `event.id` as the gate decision ID. Escalate gaps, a mismatched head or multiple matches for one proof.
