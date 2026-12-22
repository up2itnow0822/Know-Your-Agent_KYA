# Moving to WebMCP ID 2

The Lean 4 library and [native executable](native.md) enforce delegated authority at the receiving tool. The optional Node.js 24 package can sign requests and use the same gate through a synchronous adapter. All callers for a given tenant and HTTPS origin must use **one authoritative ledger**.

## From 1.x discovery and credentials

| Earlier use | Migration |
| --- | --- |
| `WebMCPIdentity`, `DIDWeb`, `AgentKeyPair` | Preserve historical records. Recheck the operator and intended role, provision a fresh Ed25519 key and enroll the approved public identity with an expiry. Transitional classes are exported from `webmcp-id/legacy`. |
| `DIDWeb.resolve`, `AgentManifestBuilder.resolve`, `WebMCPIdentity.verify` | These automatic discovery helpers have been removed. Retrieve metadata through a controlled resolver outside the gate. Native `document` and Node `didDocument` emit public documents. Enrollment still requires operator verification. |
| Legacy object signature or JWT | Preserve original statements with their corresponding verifier. The legacy helper labels new object signatures `WebMCPObjectSignature` and rejects the earlier `Ed25519Signature2020` label. Its JWT checks require a separately supplied issuer key. Reconfirm consent and issue a new scoped grant before permitting any v2 operation. |
| Agent cards, capabilities and `getTrustSignals` | Keep these as discovery hints. Define actual resource access in the receiving service's policy. Require a signed presentation at execution time. |
| Advisory spending limit | Agree on currency precision. Use positive integer minor units and an explicit per-call `maxCharge`. Fund every grant on the path, including the root. Omit a budget to withhold monetary authority. |

Do not copy legacy credentials into the grant chain, relabel archived signatures or turn a successful lookup into permission. Keep transport authentication, business policy and any existing consent service in force.

## Choose the calling interface

The CLI and adapter operate on the same native ledger. Changing the client alone requires no database conversion. The npm archive requires a separately installed, matching Linux `agent-id` executable to use the gate. Point `WEBMCP_AGENT_ID` at its absolute path in trusted service configuration. Run `agent-id doctor` and, for Node callers, the installed `webmcp-id doctor` before routing work.

| Task | Native CLI | Node.js 24 |
| --- | --- | --- |
| Create a private ledger once | `agent-id init DB` with a policy on stdin | `new AgentGate(path, policy)` |
| Use the existing ledger | Pass the existing path to subsequent commands | `new AgentGate(path)` with an absolute path |
| Send body bytes | Unpadded base64url | `Uint8Array` |
| Decide one operation | `authorize DB` | `gate.authorize(presentation, operation)` |
| Save references for a prepared batch | [`references`](reconciliation.md#save-the-map-before-submitting-a-batch) with the exact native batch on stdin | Use the local CLI with the native JSON representation, including base64url body bytes |
| Decide an ordered group | `batch DB` | `gate.authorizeBatch(items)` |
| Verify the current head | `audit DB [CHECKPOINT]` | `gate.audit(expected)` with optional terminal hash |
| Require continuity from a previous checkpoint | `audit-from DB` with saved JSON on stdin | `gate.auditFrom(anchor)` with the saved count and hash |
| Look up a missing response | [`reservations DB`](reconciliation.md#look-up-reservations-at-a-verified-head) with a protected checkpoint and saved proof digests | Use the local operator CLI against the same ledger |

Use a lowercase DNS origin without an explicit port and the exact canonical target URL, including query. Check the [operation test vector](profile.md#operation-test-vector) against your integration. Each batch item commits independently. Match every response ID to the original operation and require its own allow. An interrupted batch may have debited earlier items.

Native key files contain raw 32-byte seeds. Node's `AgentKey.backup` uses encrypted PKCS#8. Restore only with the matching signer. To change custody, pause work, enroll a replacement under the same DID and role, retire the old key and reconcile the final counters before issuing fresh grants. Follow the [rotation procedure](rotation.md). Use separate private directories for the ledger and each signing role.

If an earlier prototype used a different ledger schema, keep that database offline with its original verifier. Never initialize over an existing ledger or point two active gates at independent copies of one allowance. Quiesce the old issuer, reconcile grants and withdrawals, then enroll fresh keys and issue only reconciled remaining authority.

## Pilot and cutover

1. **Inventory.** Record the current application and issuer versions, approved identities, consent, active work, limits, policy version and withdrawal decisions. Archive trusted binaries, configuration, independent checkpoints and a consistent backup. Define who can halt execution and who reconciles downstream effects.
2. **Rehearse.** Run `make check` from source or `agent-id doctor` and `agent-id demo` from the verified archive. Follow the [four-role walkthrough](native.md#complete-local-example) in disposable storage. Check a replay refusal, cancellation of queued work, expiry and shared allowance accounting. Rehearse restoration with the actual backup mechanism before rollout.
3. **Constrain the pilot.** After independent review, choose one tenant, one non-monetary operation and one permitted principal. Set short pin and grant lifetimes, an explicit call cap and a named reviewer. Confirm that the actual approval surface shows the principal, action, resource and relevant parameters. Use synthetic requests before enabling real work. Never shadow a live operation against two consuming ledgers.
4. **Switch once.** Stop old issuance, pause execution and reconcile pending work. Resolve or expire outstanding grants, carry forward applicable withdrawals, and verify the current policy and pins. Route all workers for this tenant to the same authoritative decision service. Remove any automatic fallback to the legacy path. Save the first independently protected checkpoint.
5. **Observe.** Compare allowed decisions and their receipt IDs with business effects. Track denied reasons, latency, storage errors and unexplained balance changes without capturing raw requests. Verify a newly committed cancellation against queued work. Expand only when each accepted effect is accounted for and the latest audit agrees with its prior checkpoint.

## Rollback and restore

Pause execution and issuance on any unexplained allow, inconsistent withdrawal, unexpected debit, missing audit continuity or disagreement between the rendered consent and actual effect.

1. Stop new challenges and submissions. Preserve the current ledger, policy, binaries, decision IDs and independent checkpoints. Treat missing responses as uncertain outcomes. Reconcile every affected operation with business records before retrying.
2. If the application alone regressed, restore the previous reviewed application **only if it can continue enforcing the same decisions with the current ledger**. If necessary, leave the affected tool disabled. The legacy discovery API cannot substitute for authorization.
3. For a policy rollback, submit the prior approved rules with a new policy version, unchanged tenant and audience. Existing challenges become unusable. Withdraw grants that should no longer apply and require fresh evidence for remaining work.
4. If storage recovery is necessary, stop all writers and isolate the old files. Restore a SQLite-consistent backup in a private directory. Check owner and modes. Verify the quiescent backup's expected terminal hash with `agent-id audit DB CHECKPOINT`. Compare the restored history against the latest independent checkpoint with `agent-id audit-from DB < prior.json`. If the checkpoint lies beyond the restored history, stop and recover the missing state.
5. Reconcile balances, withdrawals, key changes, approvals and downstream effects after the backup. A stale copy can revive spent authority. Keep all copies offline if continuity is uncertain. Resume through a single gate only after recording a verified checkpoint and confirming a non-monetary decision and its receipt.

See the [operating checklist](../SECURITY.md) for file permissions, key protection and response handling.
