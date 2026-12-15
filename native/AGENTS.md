# Native bindings

## Purpose
Connect Lean to the Linux runtime libraries and local files.

## Ownership
`crypto.c` handles encoding, hashes, signatures and key files. `storage.c` implements the SQLite store. Lean owns policy and authorization.

## Local Contracts
- Match each `agentid_*` symbol, argument ownership and result type to `AgentId/Crypto.lean` or `AgentId/Storage.lean`.
- A store belongs to one `withLedger` transaction. Close the connection on commit and rollback. Report failures through the corresponding Lean interface.

## Work Guidance
Keep the system library names and the `libagentio` build in `lakefile.lean` aligned with the Linux requirements in `docs/native.md`.

## Verification
Run `make check` for the compiled bindings and known answers. Run `make exercise` for batch processing and recovery from a closed ledger.

## Child DOX Index
No child boundaries.
