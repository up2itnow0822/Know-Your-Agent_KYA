# Reconcile a lost authorization response

Pause affected operations when an `authorize` or `batch` response is lost or unreadable. An allow can commit before the caller receives a decision. It consumes the challenge and grant capacity. The tool's own durable records determine whether a business effect committed.

## Run the Linux walkthrough

Use the [native executable and its runtime libraries](native.md#run-the-native-binary), Bash, jq and GNU coreutils on a local filesystem. From the extracted native archive run this command.

```sh
bash scripts/check-reconciliation.sh ./agent-id
```

From a source checkout run `make build` and pass `.lake/build/bin/agent-id` instead. Use disposable data only. The script creates and removes a private temporary directory, keeps raw proofs and bodies out of logs, and makes no external calls. Its directories model a gate ledger, a separately protected checkpoint and a downstream booking store. In a deployment, protect the checkpoint independently of the gate host and its backups.

The gate issues one grant with two calls. The service uses the first call for `booking-101` and checks the synchronous allow before committing a local booking file. The file is both the business effect and the idempotency record. It is published atomically under its business key and synced to disk. The service then submits `booking-102` and `booking-103` in a batch with one call remaining and sends the actual CLI response to `/dev/null`. No booking is executed from that batch.

| Business key | Verified gate history | Downstream record | Operator disposition |
| --- | --- | --- | --- |
| `booking-101` | Allow for its proof | Committed under the key with the same decision ID | Record the existing result |
| `booking-102` | Allow for its proof | Absent | Capacity was reserved. Keep the effect paused while resolving its outcome |
| `booking-103` | No matching allow through the verified head | Absent | Keep the effect paused |

The script checks for quota exhaustion in the final denial as part of the fixture. A denial receipt has no proof reference to correlate with an individual item after a response is lost.

## Use the procedure on an incident

1. **Find the submitted requests.** Before submitting, durably record the request's tenant, audience, ledger, stable business idempotency key and proof reference. To derive that reference, hash the exact compact `presentation.proof` bytes with SHA-256, including both periods and excluding JSON quotes or a trailing newline. Encode the 32 hash bytes in unpadded base64url. The batch `id` only correlates the caller's input and its returned result. Use the same business key across attempts for the same intended effect and retain the association with each submitted proof reference. Keep raw proofs out of logs.
2. **Verify continuity.** Stop event-producing writes to the authoritative ledger during reconciliation. Send the earlier independently protected `{count,checkpoint}` for this tenant, audience and ledger as standard input to `agent-id audit-from DB`. Save the returned verified head. Stop on an audit failure. An older checkpoint establishes continuity through its count. Later events may still be missing after a restore.
3. **Find reservations.** Use `history DB` with JSON `after` and `limit`. Start `after` at the saved checkpoint count if that checkpoint predates all affected submissions. Otherwise start at zero. Request no more than 1,000 receipts per page and cap the final page at the verified head count. Advance `after` to the last sequence and require contiguous sequences and the verified hash at the head. Match `event.kind == "allow"` and `event.refs[0]` equal to the affected proof reference. Keep the matched `event.id` as the gate decision ID. Escalate gaps, a mismatched head or multiple matches for one proof.
4. **Check the business result.** Query the authoritative downstream store by business idempotency key. Confirm that a committed record describes the exact intended effect and carries the matched decision ID. Preserve an existing committed result. If the record is missing, unreadable or conflicts with the receipt or request, keep the effect paused and resolve the discrepancy with the downstream system. Apply this also when verified history contains no matching allow. A missing record alone never justifies resubmitting a proof, requesting fresh authorization or performing the effect. An audit receipt gives evidence of a prior reservation. Any new execution must go through the normal authorization and business idempotency checks.
