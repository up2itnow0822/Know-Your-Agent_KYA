# Acceptance evidence

## Purpose
Trace observed user journeys to the requirements in `SPEC.md` and the source revision exercised.

## Ownership
`ledger.json` records Anvil checks and fixes. `evidence/` holds command transcripts. `UAT-LOG.md` summarizes a tested revision. The root owns release decisions.

## Local Contracts
- Each check links its journey, requirement IDs, source SHA, outcome, evidence path and SHA-256 digest. Multiple revisions can share a ledger.
- Keep transcripts tied to their original commands, exit codes and source revisions. Use disposable state and keep private seeds and live databases out of evidence.

## Work Guidance
Record fixes and rerun the affected journeys. Use the per-check `head_sha` when matching results to a revision. Preserve earlier evidence.

## Verification
Follow `WORKFLOW.md` to reproduce the journeys. Check the report's revision, evidence hashes and uncovered requirements against the ledger and `SPEC.md`.

## Child DOX Index
No child boundaries. This document covers `evidence/`.
