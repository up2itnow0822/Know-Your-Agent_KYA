# Integration guides

## Purpose
Describe the wire contract and provide runnable examples for native and Node.js users.

## Ownership
`profile.md` defines the wire format and operation vector. `native.md` and `node.md` own the walkthroughs. `migration.md` covers upgrades, cutover and rollback. The root owns requirements, installation and release status.

## Local Contracts
- `scripts/check-release.sh` extracts the `bash` and `sh` blocks from `native.md`. The second walkthrough reuses the temporary ledger from the first.
- Keep the native walkthrough's decision labels, receipt matches and expected audit counts in sync. The reconciliation guide separates the verified lookup from the downstream decision.
- The reconciliation exercise extracts the marked `kya-presubmit` and `kya-recovery` blocks. Keep each a single runnable Bash example. Use a separate application-owned mapping from batch IDs to business keys.
- `scripts/package-check.mjs` runs exactly one `js` block from the installed `node.md` as an ES module.
- `rotation.md` explains how local administrators inspect broker-supplied paths and carry forward shared limits. Keep its numbers and withdrawal scopes aligned with the disposable `scripts/check-rotation.sh` example.
- `scripts/check-install.sh` runs the Bash block under **Install both packages and check their versions** in `install.md`. Derive versions from the trusted revision and stage both packages before installation. Check an interrupted install, retry and existing destination. `reconciliation.md` uses the packaged `scripts/check-reconciliation.sh` exercise.

## Work Guidance
Match examples to the packaged commands and prerequisites. Keep the native seed format distinct from Node's encrypted key backup. Document the limits of the pure Lean proofs.

## Verification
Run `make release` then `bash scripts/check-release.sh` for the native guide. Run `npm run test:package` for the installed client guide.

## Child DOX Index
- [research/AGENTS.md](research/AGENTS.md) owns the source review and design rationale.
- This document retains the wire contract, walkthroughs and migration guidance.
