# Client tests

## Purpose
Exercise the current client against the native gate and preserve historical API compatibility.

## Ownership
`compat.test.ts` covers the current SDK and ledger adapter. `preview.test.ts` checks observed allowances on the native ledger. `identity.test.ts` covers legacy exports. Root `Acceptance.lean` owns native scenarios. The scripts directory owns installed-package and cross-language checks.

## Local Contracts
- Use disposable keys and private temporary ledgers. Reopen the same ledger when asserting persistence.
- Keep the operation digest fixture consistent with the exact bytes in `docs/profile.md`.
- Keep Vitest suites under `tests/`. Both run and watch mode scope discovery to this tree so restored sources cannot double the counts.
- Exercise authorization with an unenrolled signer between valid entries. Compare the returned receipts with the same ledger's history and verify that an inconsistent response never permits execution.

## Work Guidance
Import current APIs from `src/index.ts` and historical helpers from `src/legacy.ts`. Use the compiled native executable for gate tests.

## Verification
`npm run typecheck` includes `tests/tsconfig.json`. Run `npm test` for all Vitest suites. The root `npm run verify` runs both checks.

## Child DOX Index
No child boundaries.
