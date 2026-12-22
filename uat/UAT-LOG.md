# UAT Log: Know Your Agent (KYA)

- **Status:** `PASS`
- **HEAD SHA:** `f39cc889db29cee547502f9d5a1080c72dc3e4cf7a9c8f44d1a61aa4363daf4b`
- **Checks Passed:** 10/10
- **Fixes Applied:** 4

## Checks

| Check ID | Journey | Outcome | Evidence | SHA-256 (prefix) | Summary |
| --- | --- | --- | --- | --- | --- |
| `UAT-01` | native | **PASS** | `uat/evidence/cli-native-1797911757921.txt` | `cd0c3cb1ed95` | Lean checked six theorems, known answers, ten native scenarios and the reservation demo. |
| `UAT-02` | web | **PASS** | `uat/evidence/cli-web-1797911930874.txt` | `c1216f21fcf0` | 62 client tests passed, including ordered mixed signer results, independent confirmation and receipt substitution. The HTTP demo returned 200, 403 and 403. |
| `UAT-03` | interop | **PASS** | `uat/evidence/cli-interop-1797911944272.txt` | `388703603fc7` | Lean and Node each prepared a delegated operation with binary bytes and separate approval. The other implementation verified it. |
| `UAT-04` | package | **PASS** | `uat/evidence/cli-package-1797912009132.txt` | `eca7a54e7548` | Installed the packed client, compiled a typed consumer and ran the guide and CLI. Checked metadata, setup errors, 12 denials and profile agreement. |
| `UAT-05` | recovery | **PASS** | `uat/evidence/cli-recovery-1797911811430.txt` | `dd61706a6df5` | Verified the native archive and both examples, restored 33 events and reconciled a discarded response against booking records. |
| `UAT-06` | native | **PASS** | `uat/evidence/cli-maximum-batch-1797911835029.txt` | `edb1dd9c5086` | The packaged binary allowed 64 distinct operations, refused the next as exhausted and verified 68 audit events. |
| `UAT-07` | recovery | **PASS** | `uat/evidence/cli-candidate-1797912189824.txt` | `17e011f54d5c` | Restored a clean SHA-256 bundle and checked both archives, the guide, recovery and an offline reinstall before retaining the kit. |
| `UAT-08` | recovery | **PASS** | `uat/evidence/cli-native-rebuild-1797912167533.txt` | `adcd6f49e458` | Rebuilt from the extracted native archive and repeated packaged verification through the lost-response drill. |
| `UAT-09` | package | **PASS** | `uat/evidence/cli-installation-1797912235449.txt` | `374b0627db3b` | An empty-cache install failed cleanly. Retrying installed both packages and ran the demos and reconciliation. A duplicate install preserved the first kit and the client reinstalled offline. |
| `UAT-10` | web | **PASS** | `uat/evidence/cli-discovery-1797911737951.txt` | `6ccdba9f4b1a` | During a concurrent candidate build both discovery modes found exactly two tracked suites, with 62 client tests passing once. |

## EARS Requirement Traceability
- Requirements: REQ-001, REQ-002, REQ-003, REQ-004, REQ-005, REQ-006, REQ-007, REQ-008, REQ-009, REQ-010, REQ-011, REQ-012, REQ-013, REQ-014, REQ-015
- Uncovered: None
