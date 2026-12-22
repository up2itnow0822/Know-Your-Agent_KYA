# Build and recovery tools

## Purpose
Verify the published walkthroughs, cross-language behavior and recoverability of the Linux and npm packages.

## Ownership
The root Makefile owns native builds. This directory owns Lean setup, package verification, test fixtures and candidate assembly.

## Local Contracts
- Keep the native archive rebuildable without Git or Node. Include every script used by the extracted archive and check its contents against the source.
- Use a clean, complete SHA-256 checkout for source retention. Preserve existing snapshots. Build candidate packages from the recovered commit.
- Restore source only in an external directory created by `release_scratch`. Keep final publication staging in `.lake/release` on the destination filesystem.
- Run `check-cli.sh` against the installed client and native binary. Include the lost-response drill in each native archive and run it via `check-release.sh`. Run `check-install.sh` on the assembled kit before retaining it. Preserve the empty-cache retry and the installed README demo in that check.
- Include `check-rotation.sh` in every 2.3 or later native archive. Run the drill against both the archive and staged kit, with temporary identities and a fresh ledger.
- In the reconciliation drill, verify the ordered reservation results against paginated history and separate business records. Preserve the no-retry disposition on missing responses.
- Run both named blocks in `docs/reconciliation.md`. Check invalid business-key mappings before submitting and pass the saved mapping directly to recovery. Compare all 64 references to the final receipts in the maximum batch test.
- Keep keys, ledgers and presentations in disposable private directories. Retain only the tested packages, Git bundle, commit ID and checksums.

## Work Guidance
Run npm packing serially because it recreates `dist`. Preserve both license notices and the wire identifiers. Keep repository instructions out of the installable packages.

## Verification
Run `make candidate` on Linux x86-64 with Lean 4.37 and Node.js 24. Verify the candidate with `sha256sum -c SHA256SUMS` in its output directory.

## Child DOX Index
No child boundaries.
