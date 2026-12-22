# Node.js client

## Purpose
Prepare WebMCP ID 2 messages and call the native Lean gate from Node.js 24.

## Ownership
- `index.ts` exposes the current SDK. `legacy.ts` exposes earlier identity and discovery helpers through `webmcp-id/legacy`.
- `gate.ts` adapts the native CLI. `confirmation.ts` checks native results against signed requests. `cli.ts` and `demo.ts` provide the client commands and local HTTP example. The root owns package exports and build settings.

## Local Contracts
- Use absolute paths for the executable and ledger. Pass request JSON over stdin. Require a matching native decision for each operation.
- Validate a complete batch envelope before submitting it. Preserve native denial reasons and receipts. Independently confirm the signatures, actor and receipt references for every allow before exposing any results. A failed response check may follow a reservation.
- Keep body bytes intact when converting a `Uint8Array` to unpadded base64url. Match the field ordering and operation vector in `docs/profile.md`.
- Verify preview signatures and operation binding. Check the root-to-leaf rows against signed terms and preserve the difference between zero and an absent budget.

## Work Guidance
Check changes to `profile.ts`, `wire.ts`, `grants.ts` and `operations.ts` against the Lean implementation. Keep legacy metadata separate from authorization.

## Verification
With the native executable and dependencies ready, run `npm run verify`, `make interop` and `npm run test:package` in order.

## Child DOX Index
No child boundaries.
