# Changes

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
