# Lean library

## Purpose
Decide whether the receiving tool may perform a specific operation.

## Ownership
- `Model.lean` defines the types, pure checks and proofs. `Wire.lean` defines encoding and operation digests. `Issue.lean` prepares signed messages.
- `Gate.lean` makes decisions. `Ledger.lean` manages policy, usage and receipts. `Storage.lean` and `Crypto.lean` declare the C interfaces.
- `Batch.lean` defines the shared request envelope and the local reference extractor. Its theorem covers output ID order on successful extraction.
- `Cli.lean` holds the command reference and local denial explanations. The root owns dispatch, the library entry point, acceptance suite and proof report.

## Local Contracts
- Review leaves authority unspent. An allow consumes the challenge, debits every grant and records the receipt in one transaction.
- Preview a proposal before approval. Share eligibility checks and accounting inputs across preview, review and authorization. Keep the preview on one ledger snapshot and expose remaining allowances only for the submitted chain.
- Keep operator inspection separate from the action verifier. Validate every signed link and the final enrolled holder before sharing counters and applicable stops. Retain the live stop checks in every authorization path.
- Validate the complete batch and unique IDs before processing 1–64 requests in order. Commit each decision independently.
- Extract references from the exact prepared payload without the ledger. Reject repeated proof references for recovery while retaining per-item decision semantics for batch submission.
- Share the full history traversal across audit and reservation lookup. Verify the protected prefix and terminal head before returning results. Match only the first reference of an allow. Preserve input order and report no business outcome.

## Work Guidance
Keep the gate's use of `debit` and `narrower` aligned with the theorems reported in `Proofs.lean`. Use `Example.lean` for the disposable reservation walkthrough.

## Verification
Run `make check` for the axiom report, acceptance suite, doctor and demo. Use `make interop` for changes to signed formats.

## Child DOX Index
No child boundaries.
