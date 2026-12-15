# UAT Log: Know Your Agent (KYA) 2.0.0

- **Status:** `PASS`
- **HEAD SHA:** `1f4f4ae5475d2a0d2601e29d11c17401a68122eaa28ecb9cf2edb3faa2dd1d2f`
- **Checks Passed:** 8/8
- **Fixes Applied:** 2

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797305025194.txt` | `29e380628e80` | Lean checked six theorems. The native suite passed known answers, ten scenarios and the reservation demo. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797305176238.txt` | `ea4c6bbbb7c9` | All 50 client tests passed. The HTTP demo returned 200 on first use, 403 for repeated proof and 403 after withdrawal. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797305192107.txt` | `0523b9518869` | The Lean and Node clients agreed on the binary operation digest, delegated messages and separate approval. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797305213001.txt` | `18acfe020275` | A fresh npm consumer installed its own TypeScript compiler and Node types, checked both notices, imports and guide, then ran the doctor and HTTP demo against the packaged CLI. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797305102407.txt` | `a5bdd590b2b1` | Verified native package notices, checksums, both guides, independent allowances and checkpoint continuity across a 33-event restore. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797305233929.txt` | `b5c7dbe6ddb5` | The packaged executable allowed 64 ordered requests, refused the next for exhaustion and verified the earlier checkpoint across 68 events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-candidate-1797305333616.txt` | `8c9774ea9a00` | Built both packages in a clean clone restored from the retained Git bundle. Verified the commit, both archives and source checksums. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797305309161.txt` | `b13759601259` | Rebuilt the native distribution from its extracted source and ran its packaged verification script through the 33-event recovery check. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011
- Uncovered: None
