# Operating WebMCP ID 2

The Lean gate decides whether an enrolled agent may perform one specific operation. Its native executable and the optional Node.js 24 adapter use the **same policy, SQLite ledger and audit chain**. Give the receiving service exclusive control of the executable, policy, database and operation construction. Keep agents, models and discovery data outside this trust boundary.

This release candidate is intended for evaluation. Require independent review of the application, native bindings, host configuration and operational controls before production use.

## Before accepting a real operation

1. **Prepare the host.** Use a maintained Linux x86-64 host with compatible glibc, libgcc, `libsodium.so.23` and `libsqlite3.so.0` with STRICT tables (SQLite 3.37+). Verify the release checksum through a trusted channel. Run `agent-id doctor` to exercise disposable keys and storage. Check the actual service clock, policy, storage and key inventory separately.
2. **Verify onboarding.** Authenticate the sponsor and workload, confirm the binding between DID, role and key, and set an expiry in Unix seconds. A valid signature establishes control of a key. The organization must separately establish user intent, runtime integrity and the operator's authority to delegate. Keep issuer, agent, gate and reviewer permissions separate.
3. **Protect keys.** Native `keygen` creates an **unencrypted 32-byte seed**. Use private service-owned directories with mode 0700 on encrypted storage. Keep every path component under trusted control. Key and ledger files must be regular files with one link, owned by the effective user and mode 0600. Native code clears temporary seed and signing-key buffers. Protect backups, process access and memory separately. For managed custody, supply the Lean or Node `Signer` interface from a trusted signing service.
4. **Bind the real action.** Retain TLS, transport authentication and application authorization. Build the operation from authenticated routing, trusted pricing, the exact URL and query, content type and actual bytes consumed. Reject ambiguous inputs. Include every effect-changing parameter. Match the operation to an explicit permission tuple and use integer minor units for amounts. The decoded body limit is 1 MiB. The entire CLI JSON input must fit in 2 MiB.
5. **Protect consent.** Only a trusted broker should translate consent into a short-lived grant. Make root issuance idempotent. Two grants with the same mission can carry separate allowances. For sensitive operations, require independent review, show the authenticated reviewer the actual transaction and verified context, and sign that specific presentation. Keep `preview` inside the trusted service. Shared balances reveal information about other workers' activity. Never expose them through a public endpoint or general logs. Preview, review and approval grant no permission to execute.
6. **Control execution.** Keep signing material, tokens, raw bodies and prompts out of logs, process arguments and model context. Authenticate and rate-limit challenges. Never pass an agent administrative access to the CLI, signing service or ledger. Maintain a durable idempotency key for every downstream effect and record its decision ID. A committed authorization consumes quota even if the service later fails to act.

## Decisions and uncertain outcomes

For a single operation require both an `authorize` exit code of 0 and the JSON boolean `allowed: true`. Exit 1 reports a denial. Exit 2 usually signals a command or input error. Treat all malformed responses, signals, missing results and timeouts as no permission. Do not execute a different operation after a successful decision.

For `batch`, assign a unique ID per item and keep the corresponding business request. Submit 1–64 items within the total input bound. Require exit 0, the expected number of results and the exact ordered IDs. Act only on items whose `decision.allowed` is the boolean `true`. The gate validates the envelope before processing, then commits **each decision independently** in order. A batch can succeed with no allowed items. A later denial leaves earlier debits in force.

If the caller loses the response or cannot verify it, some decisions may have committed. Pause the affected work and [reconcile its receipts, proof digests, business idempotency keys and downstream results](docs/reconciliation.md) before retrying. Never infer that a missing response restored an allowance. Use separate business transactions if the application needs a group of effects to succeed or fail together.

## Single authoritative ledger

Use one authoritative local database for each tenant and HTTPS origin. Route all workers to its decision service. Independent database copies multiply allowances. Use a local filesystem with reliable locks, avoid network filesystems, and keep offline copies out of service.

Initialize a fresh path once with `agent-id init DB` and the approved policy on standard input. Thereafter use the existing file. The native storage layer rejects SQLite URI paths and in-memory databases. It checks the ledger table and expiry index. The ledger contains policy, public pins, roles, withdrawals, outstanding challenges, usage, a clock high-water mark and event history.

Each native transaction uses `BEGIN IMMEDIATE`, a three-second busy timeout and full synchronous writes. Audit and history also take the write lock. Plan full audits outside peak traffic. Monitor free space, contention, refusal rates, clock synchronization and service latency. Challenge, preview, review and authorization transactions prune expired challenges and usage. The live challenge cap is 4,096 per ledger. If time moves behind the recorded clock, pause service and restore correct time. Never reset the database to clear an availability problem.

### Optional Node.js 24 adapter

Install the matching native binary separately and set `WEBMCP_AGENT_ID` to its trusted absolute path. Use an absolute database path. Supply an initial policy to `new AgentGate(path, policy)` only when creating a new database. Use `new AgentGate(path)` for an existing native database. The adapter runs synchronous child processes, so isolate it from latency-sensitive event loops. Check the result of `gate.authorize` for an explicit allow. Treat an exception from `gate.authorizeBatch` as an uncertain batch outcome and reconcile before retrying. Administrative calls may throw, and input validation can refuse a request before a native receipt exists. Use `gate.auditFrom(anchor)` with an independently stored checkpoint for continuity checks.

The optional `AgentKey.backup` uses encrypted PKCS#8. Protect the passphrase and backup separately. The native CLI expects its own raw seed format. Keep recovery material within the corresponding signer implementation and enroll fresh keys when changing custody.

### Rotation, withdrawal and policy

Restrict `agent-id inspect DB` to trusted local operators who already administer the ledger and handle the broker's signed grants. Never forward this command through the public tool interface. It can disclose identity, remaining balances and withdrawal targets for a stopped path. Keep records and output private. It takes a transaction lock and checks the ledger clock. It neither authorizes an operation nor establishes that all grants are known.

Pause affected work. Enroll a fresh key for the same DID and role and confirm `active` with `agent-id status DB` and a JSON `kid` on standard input. Retire the previous key, reconcile the final counters and outstanding effects, then issue replacement grants within the remaining consent. If the existing key can no longer be trusted, retire it immediately. Enrollment cannot overwrite a pin. A retired planner key also stops downstream grants that depend on its signature. See the [rotation drill](docs/rotation.md).

Submit the chosen withdrawal as JSON on standard input to `agent-id withdraw DB`. For example, `{"kind":"cancel","value":"order-17"}` stops that mission in the selected ledger.

| Kind | Value | Effect on subsequent decisions |
| --- | --- | --- |
| `retire` | Key thumbprint | Stops one signing key |
| `disable` | DID | Stops the identity and prevents new enrollment |
| `revoke` | Grant reference from `actor.grantRefs` | Stops that grant and its dependent handoffs |
| `cancel` | Mission ID | Stops all grants for the mission |
| `disablePrincipal` | Principal ID | Stops grants for the principal |

These stops persist permanently in the ledger. Stop renewal at the issuer and independently recall in-flight downstream work. For a policy change, use `agent-id policy DB` with the full new policy, a different version and the same tenant and audience. The new revision invalidates outstanding challenges. Explicitly revoke grants that must cease to apply.

## Audit and recovery

Keep ready batches and their business-key mappings private. Treat proof references as sensitive identifiers. The [pre-submission procedure](docs/reconciliation.md#save-the-map-before-submitting-a-batch) uses local files to illustrate how a service can retain the association before handing a request to the gate. Protect the parent directory and its backups. Restrict retention of raw presentations, approvals and operation bodies. A successful `references` call establishes no authority and performs no signature verification.

Page through `history` with `{"after":0,"limit":1000}` and advance `after` to the last event sequence. Keep identifiers opaque and protect the mapping to principals. Allow receipts contain the proof digest and grant references. Hashes can remain linkable. Store only the minimum data needed for reconciliation and apply an explicit retention policy.

For a lost response, restrict `reservations` to trusted local operators. A lookup checks the entire history in the same type of SQLite transaction as an audit and may delay new decisions on a large ledger. Pause the affected work and protect the checkpoint independently. Treat a matching decision as evidence of reserved capacity only. A restored ledger may omit later work. Consult the [downstream record](docs/reconciliation.md#check-the-business-result) before resolving the incident.

Save the complete `{count,checkpoint}` result of `agent-id audit DB` in an independently protected system, bound to its tenant, origin and ledger. Use a fresh destination for each checkpoint. A chain stored only beside the database cannot establish whether history has been replaced.

- `agent-id audit DB CHECKPOINT` verifies the whole chain and requires the hash to equal the **current** head. Use this for a quiescent backup with a known terminal hash.
- `agent-id audit-from DB < prior.json` verifies the whole chain and checks the **earlier** hash at the saved count. It permits later entries and returns the current head. It fails if the prior count is missing or its hash differs.
- The audit covers the event chain. Reconcile live balances, withdrawals and business effects independently. A successful audit against an older checkpoint cannot prove that every later event survived.

Use SQLite-consistent backups or stop all writers before copying the ledger. Keep backups encrypted and preserve permissions. Isolate damaged or stale copies. On recovery, disable issuance and execution, restore to an isolated private path, verify the most recent independent checkpoint and reconcile subsequent operations before enabling a single writer path. If continuity is uncertain, keep the gate closed. Follow the [migration and rollback guide](docs/migration.md).

## Assurance and reporting

The [Lean proofs](docs/profile.md#scope-of-the-lean-proofs) cover specific properties of the pure delegation and accounting functions and the order of extracted item IDs. They leave parsing, cryptography, native bindings, storage, clock, transport, host, optional SDK and downstream execution outside their scope. See the [native guide](docs/native.md) for the operational contract.

Report concerns privately to the project maintainer through an approved channel. Include the release version, platform, affected command, observed result and a minimal example with disposable data. Exclude production tokens, private keys, customer identifiers, live databases and raw request bodies.
