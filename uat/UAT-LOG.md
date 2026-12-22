# UAT Log: Know Your Agent (KYA)

- **Status:** `PASS`
- **HEAD SHA:** `2ec7f43f7aa4bc5e70e32571662e8fa9cc7049a4bc820b7af5e7cdcaf8ea27b5`
- **Checks Passed:** 12/12
- **Fixes Applied:** 5

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797919155197.txt` | `84a015047568` | Lean checked ten theorems, known answers and 17 scenarios. ID order, extraction before and after approval, repeated proofs, actual reservations and remaining authority agreed. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797919323883.txt` | `cde2243f68c9` | 66 tests passed across three suites, including per-link allowances, mixed signer decisions and proof correlation. The HTTP demo returned 200, 403 and 403. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797919340555.txt` | `9ccd86fc2783` | Lean and Node each prepared a delegated operation with binary bytes and separate approval. The other implementation verified it. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797919379630.txt` | `b6cbd5cafdac` | Installed the packed client, compiled a typed consumer and ran the guide and CLI. Checked review context, metadata, setup errors, 12 denials and profile agreement. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797919220453.txt` | `9281daf58bd9` | Matched the approved reference to preview and receipt. Traced three decisions, restored at event 29, verified continuity through event 33, recovered a lost batch and rotated a worker. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797919234053.txt` | `6cd830802355` | All 64 references matched the corresponding allows. Invalid inputs produced no partial list. Checked exhaustion on request 65 and the 68-event audit. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-candidate-1797919622158.txt` | `9d704df1d42a` | Restored the source bundle, verified all 64 references, rebuilt the native archive, installed the pair, ran both published recovery blocks and reinstalled the client offline. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797919562549.txt` | `e1e03d3dd246` | Rebuilt from the archive and ran both native walkthroughs, approved reference preparation, failed lookup retry, lost response recovery and worker rotation. |
| `UAT-09` | package | **PASS** | `uat/evidence/cli-installation-1797919662291.txt` | `e31ababa0d4f` | Retried installation, ran the installed approved-batch and handover exercises, checked README commands and the existing installation, then reinstalled the client offline. |
| `UAT-10` | web | **PASS** | `uat/evidence/cli-discovery-1797919141146.txt` | `b8e7ad3c4ecd` | During a concurrent candidate build both discovery modes found exactly three tracked suites, with 66 client tests passing once. |
| `UAT-11` | recovery | **PASS** | `uat/evidence/cli-rotation-1797919571936.txt` | `30aecea7396d` | Two workers spent six of seven dollars. Inspection preserved the audit head and shared allowance across key rotation. Old and cancelled approvals were denied. |
| `UAT-12` | recovery | **PASS** | `uat/evidence/cli-reservations-1797919578834.txt` | `266ec13929f8` | Rejected missing, wrong and duplicate IDs. Joined shuffled keys and discarded the batch response. The saved map recovered one matching allow and one no-match through the verified head. Checked the business record. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011, REQ-012, REQ-013, REQ-014, REQ-015, REQ-016, REQ-017, REQ-018, REQ-019, REQ-020, REQ-021, REQ-022, REQ-023, REQ-024, REQ-025, REQ-026, REQ-027
- Uncovered: None
