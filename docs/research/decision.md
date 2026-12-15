# Decision record · WebMCP ID 2

15 December 2026 UTC. Read the [market comparison](market.md), [standards analysis](standards.md) and [identity lifecycle](identity-lifecycle.md) together. The [wire profile](../profile.md) defines the implementation contract.

## The receiving tool owns the decision

Consider a tool receiving a request to reserve funds on a revised invoice. The agent is listed in a directory, the user signed in and the planner handed the job to a worker. The tool still needs to know which invoice was approved, how much the other workers spent and whether the job was cancelled while queued. The tool is the first party that can establish the actual business action and the last party that can prevent execution.

Use a Lean 4 authorization library and native executable at that boundary. Keep the existing identity provider, transport authorization and business policy. Bind each permitted role to operator-approved Ed25519 keys. Accept grants from the configured authority for the tenant and HTTPS origin. Require a signed, time-limited chain of handoffs, a one-use challenge tied to the real operation and an independent signature where the tool requires review. Keep current withdrawal and spending state in one SQLite ledger per tenant and origin.

## What changed from version 1

In the `f014bdd` baseline, `src/identity.ts` exposed DID documents, credential issuance and verification methods, discovery manifests and Agent Cards. Its `verify(did)` method resolved a document, checked for a first verification method and read advertised capabilities. It could return `valid: true` with an empty credential list. The separate credential verification functions were not invoked by that method. Those results were useful for discovery. They did not establish possession on this call, an authorized principal, a spending limit or current consent.

Treat previously published identifiers as migration inputs. Recheck the controller, issue new key bindings, reconfirm authority and issue narrowly scoped grants. Never turn a legacy capability label or advertised maximum spend into an executable permission.

## Why these choices

| Alternative | Where it works well | What drove this decision |
| --- | --- | --- |
| Directory and managed gateway alone | A single provider controls workload onboarding, user delegation and all receiving tools | Our target tool accepts workflows across providers. Keep sponsorship and runtime proofing upstream while the resource owner checks the actual business operation. |
| Offline signed capability alone | Verification must continue without contacting a central service and delayed revocation is acceptable | Two disconnected workers can each observe the same remaining allowance. A shared spending ceiling and cancellation of queued work require a common, ordered decision. |
| Authorization service with a policy language | An organization needs rich policy across many services | A policy engine can further restrict access. A separate read of remaining balance followed by an independent write cannot reserve the final call safely. Keep the read and debit together. |
| Public registry or reputation score | Open discovery and independent assessments are important | A private mission and revocable consent need a current decision from the resource owner. Publishing the relationship creates additional privacy and governance obligations. |
| Generic signed HTTP request | Parties agree which transport fields to cover and can reconstruct them across intermediaries | The business action also depends on a tuple, revision, exact bytes, charge and parent authority. Bind them in one typed application proof and retain transport controls. |

## Enforcement and tradeoffs

- **Local trust.** A principal is an opaque statement by the broker. The tool can restrict it through policy and withdraw it locally. Validating a signing key alone cannot establish that the principal gave informed consent. Authenticate the principal and store consent evidence at the broker.
- **Handoffs.** Every grant binds the next holder's name and key. A child fixes the parent reference and preserves tenant, audience, principal and mission. Its time, calls, scopes and budget can only narrow, and depth must decrease. Every ancestor remains subject to current checks.
- **Operation proof.** Bind a fresh challenge, leaf grant and exact operation digest to the final holder. Review is advisory until the configured reviewer signs and the gate rechecks current state. The application must derive all effect-changing parameters independently and represent them in the signed operation.
- **Atomic reservation.** [SQLite immediate transactions](https://www.sqlite.org/lang_transaction.html) serialize writers and can fail when busy. An allow consumes the challenge, charges every grant and appends its receipt before returning. Native batch submissions share process startup overhead. Each item has its own transaction, so the batch can partly commit. Budget is charged on authorization even if the downstream effect fails. The application owns durable idempotency, reconciliation and settlement.
- **Accountability.** Event hashes and an independent archive of count and checkpoint support continuity checks, including a saved prefix after later appends. Keep the checkpoint archive outside the gate. A hash chain within the same database cannot establish that the whole database is current. Use separate business records to establish what actually happened.

The six Lean theorems cover the pure delegation and debit functions. Signed encoding, issuer diligence, reviewer behavior, C bindings, system libraries, transaction isolation and application integration require their own evidence. The custom wire profile and single-writer database add operational cost. A multi-region deployment would need one authoritative service or equivalent strongly consistent accounting. Evaluate this design first with non-monetary operations and an independently reviewed deployment. Measure authorization latency, cancellation behavior, duplicate effects, recovery and the amount of personal data needed to explain a decision.
