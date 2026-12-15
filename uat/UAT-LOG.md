# UAT Log: Know Your Agent (KYA) 2.0.0

- **Status:** `PASS`
- **HEAD SHA:** `f4cdd70ad2153180a2b2efe2ae2099a0cb1f5d0fc3e0b9bf0c4170da99a840bb`
- **Checks Passed:** 7/7
- **Fixes Applied:** 0

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797303346292.txt` | `813ec2885d27` | Lean checked six theorems. The native suite passed known answers, ten scenarios and the reservation demo. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797303366009.txt` | `04577d1c909b` | All 50 client tests passed. The HTTP demo returned 200 on first use, 403 for repeated proof and 403 after withdrawal. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797303371505.txt` | `ff31739b99f3` | The Lean and Node clients agreed on the binary operation digest, delegated messages and separate approval. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797303384851.txt` | `1dad29cec213` | The installed npm archive included both licenses and passed CommonJS, ESM, TypeScript, legacy import, guide and CLI checks. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797303395522.txt` | `eec78449e92b` | Verified native package notices, checksums, both guides, independent allowances and checkpoint continuity across a 33-event restore. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797303408235.txt` | `33793403ac0b` | The packaged executable allowed 64 ordered requests, refused the next for exhaustion and verified the earlier checkpoint across 68 events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-clone-1797303432048.txt` | `ad880feabce0` | Recovered the exact SHA-256 revision from a standalone Git bundle, rebuilt the native and Node client suites and verified a clean checkout. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011
- Uncovered: None
