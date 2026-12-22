# Changes

## 2.5.0 · 2026-12-22 · local evaluation

- Added `agent-id references` for a ready batch, including approved requests. The command extracts proof references without a ledger. Lean proves that successful extraction preserves the input ID sequence.
- The [pre-submission guide](docs/reconciliation.md#save-the-map-before-submitting-a-batch) saves a private mapping between proof references and the application's business keys. The exercise uses it to recover a lost response.
- The signed messages, ledger format and existing batch behavior are unchanged. Independent release assessment remains open.

## 2.4.0 · 2026-12-22 · local evaluation

- Added `agent-id reservations DB` and Lean's `reservations` to match saved proof digests against verified history in one local call. The [recovery drill](docs/reconciliation.md) compares those matches with paginated history and a separate business record.
- The [native example](docs/native.md#complete-local-example) now labels an approval refusal, an allowed reservation and a refused replay. It connects all three decisions to their receipts.
- The wire format, stored ledger and Node signing interface are unchanged. Independent release assessment remains open.

## 2.3.0 · 2026-12-22 · local evaluation

- Added `agent-id inspect DB` and Lean's `inspectGrants` for local ledger administrators to check one signed path. A verified, unexpired path can report both remaining counters and applicable stops, even after retirement.
- Added a Lean proof that remaining capacity and recorded usage account for each valid limit. The packaged [worker rotation drill](docs/rotation.md) checks that a handover preserves shared usage and that retirement and cancellation stop queued approvals.
- The WebMCP ID 2 protocol, ledger, Node signing API and authorization decisions remain compatible. Independent release assessment remains open.

## 2.2.0 · 2026-12-22 · local evaluation

- Added `agent-id preview DB` and `AgentGate.preview` to show remaining calls, money and shortfalls for each grant on a verified proposal. A preview reserves nothing. Authorization checks the current state again.
- Added two Lean theorems relating successful debits to shortfalls and remaining capacity. The packaged walkthroughs pair a trusted invoice record with the active worker, reviewer and allowances.
- Existing decisions, receipt fields, signed messages and stored data remain compatible. Independent release assessment remains open.

## 2.1.0 · 2026-12-22 · local evaluation

- Preserved independent native decisions and receipts in Node batches with unenrolled signers. The adapter checks every proposed allow against the signatures, actor, operation and proof references before returning the batch. A failed response check may follow a committed reservation.
- Added help for individual commands, version checks, setup diagnostics and local denial explanations. Try `agent-id explain untrusted`.
- Added a [matching kit installation](docs/install.md) and [lost-response drill](docs/reconciliation.md). Select a trusted main revision and stage the installation so an interrupted download can be retried. Candidate builds restore the source outside the checkout to keep test discovery isolated.
- The WebMCP ID 2 profile and ledger format are unchanged. Independent release assessment remains open.

## 2.0.0 · 2026-12-15 · release candidate

- Continued WebMCP ID development in Know Your Agent (KYA) from source revision `1c51a2a79dc211c9e74c5a8f381ee67fdbcb7fd7`. The project name and repository changed. Existing CLI, npm and signed protocol identifiers remain compatible.
- Added a Lean 4 library and a standalone Linux CLI with native C bindings to libsodium and SQLite. The native build is independent of Node.
- Added pinned Ed25519 roles and rotation, short-lived grants, narrower delegation, exact operation proofs, independent approval, mission and principal withdrawal, and shared spending and call limits.
- Added six machine-checked properties of the debit and delegation rules. Added acceptance scenarios using real keys, clock expiry, competing transactions, rollback and checkpoint verification.
- Added bounded ordered batches with an independent transaction per request. Historical checkpoints can now be verified after the ledger advances.
- The optional Node.js 24 adapter signs messages and calls the same Lean decision point. Existing discovery APIs are isolated under `webmcp-id/legacy`. See [migration](docs/migration.md).
- Local evaluation only. Production release requires security assessment and deployment review.

## 1.0.0

Original web identity, discovery and statement helpers.
