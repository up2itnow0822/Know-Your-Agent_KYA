# UAT Log: Know Your Agent (KYA) 2.0.0

- **Status:** `PASS`
- **HEAD SHA:** `c8c8efa096923b54543d96e45ded7f2d58192b3763977c166f5864c9693789f3`
- **Checks Passed:** 8/8
- **Fixes Applied:** 1

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797303747368.txt` | `497e988c27cc` | Lean checked six theorems. The native suite passed known answers, ten scenarios and the reservation demo. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797303801685.txt` | `270040dc1a65` | All 50 client tests passed. The HTTP demo returned 200 on first use, 403 for repeated proof and 403 after withdrawal. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797303811086.txt` | `b6e16911afc9` | The Lean and Node clients agreed on the binary operation digest, delegated messages and separate approval. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797303826486.txt` | `c4139aa4b84e` | The installed npm archive included both licenses and passed CommonJS, ESM, TypeScript, legacy import, guide and CLI checks. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797303765464.txt` | `499b7b554155` | Verified native package notices, checksums, both guides, independent allowances and checkpoint continuity across a 33-event restore. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797303794032.txt` | `2e56f422c511` | The packaged executable allowed 64 ordered requests, refused the next for exhaustion and verified the earlier checkpoint across 68 events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-clone-1797303825694.txt` | `0ff4d5a208b6` | Recovered the exact SHA-256 revision from a standalone Git bundle, rebuilt the native and Node client suites and verified a clean checkout. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797303843656.txt` | `4b56489d52a8` | Ran the complete documented build inside the extracted Linux package, then exercised the rebuilt package with its included check script. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011
- Uncovered: None
