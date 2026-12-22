# UAT Log: Know Your Agent (KYA)

- **Status:** `PASS`
- **HEAD SHA:** `b7df960d5d22392d4247ffdbd23b7164bfe1febb0c6d40770f9f1483ae0378c2`
- **Checks Passed:** 10/10
- **Fixes Applied:** 4

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797913151871.txt` | `5a70da794476` | Lean checked eight theorems, known answers, twelve native scenarios and the reservation demo, including shared balances, stale previews and unchanged usage. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797913326495.txt` | `dcc372dced00` | 65 tests passed across three suites, including per-link allowances, mixed signer decisions and proof correlation. The HTTP demo returned 200, 403 and 403. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797913344475.txt` | `f131792c53a3` | Lean and Node each prepared a delegated operation with binary bytes and separate approval. The other implementation verified it. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797913395992.txt` | `a21d0fe090f7` | Installed the packed client, compiled a typed consumer and ran the guide and CLI. Checked review context, metadata, setup errors, 12 denials and profile agreement. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797913227983.txt` | `f496ad7fd749` | Verified the native archive and both examples, previewed before approval, restored 33 events and reconciled a discarded response against booking records. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797913244884.txt` | `d754f55f4970` | The packaged binary allowed 64 distinct operations, refused the next as exhausted and verified 68 audit events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-candidate-1797913511444.txt` | `da96fb9707d7` | Restored a clean SHA-256 bundle and checked both archives, the guides, recovery and an offline reinstall before retaining the kit. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797913549113.txt` | `3a3424d4e0f8` | Rebuilt from the extracted native archive and repeated packaged verification through the lost-response drill. |
| `UAT-09` | package | **PASS** | `uat/evidence/cli-installation-1797913553589.txt` | `87a24a6873ea` | An empty-cache install failed cleanly. Retrying installed both packages and ran the demos and reconciliation. A duplicate install preserved the first kit and the client reinstalled offline. |
| `UAT-10` | web | **PASS** | `uat/evidence/cli-discovery-1797913095981.txt` | `fc16dd6d3037` | During a concurrent candidate build both discovery modes found exactly three tracked suites, with 65 client tests passing once. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011, REQ-012, REQ-013, REQ-014, REQ-015, REQ-016, REQ-017, REQ-018
- Uncovered: None
