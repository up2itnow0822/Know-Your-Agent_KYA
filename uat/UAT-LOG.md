# UAT Log: Know Your Agent (KYA)

- **Status:** `PASS`
- **HEAD SHA:** `762de540c5f025852a1fb01dab26efd2b7bc223ec514933ec7c7164e888ca08e`
- **Checks Passed:** 10/10
- **Fixes Applied:** 3

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797910678384.txt` | `4f64862b5121` | Lean checked six theorems, known answers, ten native scenarios and the reservation demo. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797910894785.txt` | `65bf5488533d` | 62 client tests passed, including ordered mixed signer results, independent confirmation and receipt substitution. The HTTP demo returned 200, 403 and 403. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797910918698.txt` | `832c7185d39b` | Lean and Node each prepared a delegated operation with binary bytes and separate approval. The other implementation verified it. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797910995324.txt` | `b5bd03836f02` | Installed the packed client, compiled a typed consumer and ran the guide and CLI. Checked metadata, setup errors, 12 denials and profile agreement. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797910776266.txt` | `2f7ffd14f22e` | Verified the native archive and both examples, restored 33 events and reconciled a discarded response against booking records. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797910807558.txt` | `bec807abb09e` | The packaged binary allowed 64 distinct operations, refused the next as exhausted and verified 68 audit events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-candidate-1797911125112.txt` | `650ee16e2a4f` | Restored a clean SHA-256 bundle and checked both archives, the guide, recovery and an offline reinstall before retaining the kit. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797911133485.txt` | `0ee31488ef38` | Rebuilt from the extracted native archive and repeated packaged verification through the lost-response drill. |
| `UAT-09` | package | **PASS** | `uat/evidence/cli-installation-1797911156770.txt` | `1e53681803fa` | Ran the published installation in an empty home, checked the matching versions, exercised both demos and reconciliation, and ran doctor after an offline reinstall. |
| `UAT-10` | web | **PASS** | `uat/evidence/cli-discovery-1797910629140.txt` | `9a3a719befa9` | During a concurrent candidate build both discovery modes found exactly two tracked suites, with 62 client tests passing once. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011, REQ-012, REQ-013, REQ-014, REQ-015
- Uncovered: None
