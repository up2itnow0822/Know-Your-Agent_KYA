# UAT Log: Know Your Agent (KYA)

- **Status:** `PASS`
- **HEAD SHA:** `db156b29cec0e567c9d0f8d845ca49e2e8dc92a307e4ec6d1b3b31a4c8f7df31`
- **Checks Passed:** 12/12
- **Fixes Applied:** 5

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797917628416.txt` | `92944690b2b4` | Lean checked nine theorems, known answers and 16 scenarios. Lookup matched across a checkpoint, preserved input order through 64 items and refused incomplete or ambiguous evidence. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797917815866.txt` | `6ade3f20d15d` | 66 tests passed across three suites, including per-link allowances, mixed signer decisions and proof correlation. The HTTP demo returned 200, 403 and 403. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797917830010.txt` | `045256f30186` | Lean and Node each prepared a delegated operation with binary bytes and separate approval. The other implementation verified it. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797917870537.txt` | `60cd01df2926` | Installed the packed client, compiled a typed consumer and ran the guide and CLI. Checked review context, metadata, setup errors, 12 denials and profile agreement. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797917703825.txt` | `3184055b9dc5` | Matched the approval denial, allow and refused replay to verified events. Signing preserved balances and audit history. Restored 33 events, reconciled missing responses and rotated a worker. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797917719455.txt` | `b4e716300316` | The packaged binary allowed 64 distinct operations, refused the next as exhausted and verified 68 audit events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-candidate-1797918148105.txt` | `7eab4b9bbf47` | Restored a clean bundle, checked decision labels, installed both archives, exercised the incident guide, verified rotation and tested an offline client reinstall. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797918072436.txt` | `57964cd83959` | Rebuilt from the extracted native sources and verified the two walkthroughs, labeled decisions, failed lookup retry, missing responses and rotation. |
| `UAT-09` | package | **PASS** | `uat/evidence/cli-installation-1797918188530.txt` | `4bce7640a658` | Retried the installation, ran the exact incident recipe and rotation, exercised installed README commands, preserved an existing installation and reinstalled the client offline. |
| `UAT-10` | web | **PASS** | `uat/evidence/cli-discovery-1797917608448.txt` | `cde8f10b4c71` | During a concurrent candidate build both discovery modes found exactly three tracked suites, with 66 client tests passing once. |
| `UAT-11` | recovery | **PASS** | `uat/evidence/cli-rotation-1797918090896.txt` | `af07be6b7fdc` | Two workers spent six of seven dollars. Inspection preserved the audit head and shared allowance across key rotation. Old and cancelled approvals were denied. |
| `UAT-12` | recovery | **PASS** | `uat/evidence/cli-reservations-1797918097616.txt` | `474190caec7c` | Compared the lookup with verified pages and a booking record. Preserved a live challenge, account usage and audit head. Identified an incomplete report and retained the checkpoint on retry. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011, REQ-012, REQ-013, REQ-014, REQ-015, REQ-016, REQ-017, REQ-018, REQ-019, REQ-020, REQ-021, REQ-022, REQ-023, REQ-024
- Uncovered: None
