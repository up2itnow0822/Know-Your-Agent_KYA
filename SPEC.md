# Know Your Agent (KYA) · WebMCP ID 2 acceptance contract

The decision point is a Lean 4 library or local executable called by a trusted service. Each tenant and HTTPS origin uses one authoritative SQLite database. The service supplies policy and operations from its own trusted routing, pricing and exact request bytes.

| ID | Required behavior |
| --- | --- |
| REQ-001 | When an administrator enrolls, rotates or retires an Ed25519 key, the gate shall enforce identity, role, key continuity and current validity independently of discovery. |
| REQ-002 | When authority is delegated, each grant shall be signed, short-lived, linked to its parent and limited by principal, mission, tenant, audience, permission tuples, time, budget, count and depth. |
| REQ-003 | When an agent calls a tool, the gate shall require the final holder to bind a fresh single-use challenge to the grant and exact operation including query, body and price. |
| REQ-004 | Where policy requires a reviewer, the verifier shall require an independent enrolled approver's signature over this presentation and operation. |
| REQ-005 | When workers share an allowance, an allow shall atomically consume one challenge and all ancestor quotas. Withdrawal and exhaustion shall persist across connections and restarts. |
| REQ-006 | When recording outcomes, the gate shall expose stable reasons and hash-linked receipts without storing raw grants, bodies or prompts. If state cannot be used, it shall refuse authorization. |
| REQ-007 | When integrating, a developer shall be able to install the optional packed client, exercise a local HTTP tool and separate earlier metadata from the current profile. |
| REQ-008 | When building on Linux, Lean shall implement the primary gate and check the pure accounting and delegation theorems. The CLI shall operate without a Node runtime. |
| REQ-009 | When Lean and Node exchange a signed delegated request, each shall validate signatures and agree on the digest of a binary operation. Lean shall make the final authorization decision. |
| REQ-010 | When receiving a batch, validate the entire envelope, including unique IDs, before making any decisions. Process 1–64 entries independently in order. A repeated proof cannot reserve twice. |
| REQ-011 | When given a historical checkpoint, verify that exact count and hash within the complete current chain. Reject a mismatched, zero or future checkpoint. Preserve prior usage and single use across a quiescent restore. |
| REQ-012 | When a well-formed batch contains an unenrolled signer, the Node adapter shall preserve ordered native decisions and receipts. Before returning any allow it shall verify the signatures, actor, operation, proof and grant references against that request. Withhold all results on an inconsistent response. |
| REQ-013 | When an operator requests help or version information, both tools shall respond without reading a request or opening a ledger. The native CLI shall explain each denial code locally. Invalid commands shall exit with status 2. |
| REQ-014 | When an authorization response is lost, the packaged recovery exercise shall locate reservations in verified history by proof digest, compare them with independent business records and leave uncertain effects paused. |
| REQ-015 | When building a candidate, keep restored trees outside the working source tree. An operator shall be able to verify the expected revision and install and run both matching packages from the kit. An interrupted client download shall leave the final destination free for a retry. A repeated installation shall preserve the existing kit. |
| REQ-016 | When a trusted service previews a verified proposal before approval, return the observation time, invocation digest, actor, remaining calls and optional funds, and shortfalls for that exact operation on each submitted grant in root-to-leaf order. Report dynamic exhaustion. Reject other ineligible requests and attached approvals without returning balances. |
| REQ-017 | Repeated previews shall leave unexpired challenges, live grant usage and event history unchanged. Normal expiry cleanup may remove expired records. At authorization, recheck current state after any sibling spending. Lean shall prove that both shortfalls vanish exactly when the pure debit succeeds and that an accepted debit reduces the remaining amounts exactly. |
| REQ-018 | The Node adapter shall verify the preview against the signed presentation and trusted operation. Installed examples shall pair the receiving service's business context with an identified worker, reviewer, observation time and remaining allowances, then require fresh authorization. |
| REQ-019 | When a local ledger administrator submits one signed path, inspect every grant, binding and current enrollment including the final holder. Reject an invalid or expired path without partial results. Report verified unexpired paths in order, with observation time, grant references, holder keys, remaining calls and optional funds. Lean shall prove that each remaining amount plus recorded usage equals the signed ceiling for valid counters. |
| REQ-020 | For an otherwise verified path, report each applicable withdrawal and the first affected grant. The report shall require no operation or worker proof, issue no permission, consume no live challenge or usage and append no event. Authorization shall still enforce withdrawals. |
| REQ-021 | When rotating a worker, show that parent usage survives a replacement under the same DID. Verify a fresh replacement allow debits the same parent and new leaf once. In a separate packaged rehearsal demonstrate that retirement and mission cancellation block queued approvals even when the replacement key is active. |
| REQ-022 | When a local operator submits a protected checkpoint and 1–64 distinct proof digests, verify the entire receipt chain in one transaction. Return the verified head and an ordered result for every digest. Match a single allow by its first reference, even before the checkpoint, or report no matching allow through that head. Reject invalid input, failed verification and multiple matches without partial output. |
| REQ-023 | The reservation lookup shall preserve challenges, usage and audit history. The packaged incident drill shall cross-check results against verified pages and an independent business record. Keep uncertain effects paused. A match conveys neither new permission nor a business outcome. |
| REQ-024 | The native walkthrough shall distinguish an approval refusal, a reservation and a refused replay by exit status, decision, reason and receipt ID. Show that signing alone changes neither the audit head nor balances. Match the three decisions to verified history. |
| REQ-025 | Given a ready batch of 1–64 items, return only ordered item IDs and compact invocation proof digests without accessing the ledger or granting authority. Accept approved presentations. Prove ID order in Lean and compare digests with the proposal and subsequent allow receipts. |
| REQ-026 | Reference extraction shall reject invalid batch envelopes, malformed invocation encoding, duplicate IDs and repeated proof references with exit 2 and no partial result. Batch submission shall retain its existing independent decisions for repeated proofs with distinct IDs. |
| REQ-027 | The packaged procedure shall privately save a business-key and proof-reference map before submitting the exact approved batch. Join by ID despite shuffled input, stop before submission on an incomplete or inconsistent mapping, and recover a lost response directly from the saved file without executing or retrying uncertain work. |

## Trust boundaries

| Risk | Enforced control | Remaining responsibility |
| --- | --- | --- |
| Misattribution | Trusted key pins, roles and proof of possession | Sponsor proofing, workload integrity and signer isolation |
| Changed operation | Signature binds expected URL, method, body, action, resource, price and content type | Map the actual routed request and bind all effect-changing parameters |
| Disputed action | Random receipt ID, grant references and audit chain | Keep independent checkpoints and business receipts |
| Data exposure | Minimal routine receipt fields | TLS, volume encryption, log policy, retention and pseudonymization |
| Unavailable decision point | Bounded inputs, challenge cap, time window, closed failure mode | Rate limiting, capacity planning, disk and clock monitoring |
| Expanded authority | Exact tuples, narrowing delegation, local rules, withdrawal and approval | Consent verification and application-level policy |

Every allow reserves capacity even when business execution fails. Application idempotency is external. No analytics are sent. Roll out one isolated pilot at a time and never fall back to old metadata for access.
