# Know Your Agent release verification

The KYA 2.0.0 candidate is for local evaluation. Its [Anvil acceptance log](uat/UAT-LOG.md) records eight passing checks covering all eleven [requirements](SPEC.md). Release clearance remains open pending an independent security assessment.

## Source continuity

KYA starts from the Apache-2.0 repository's initial commit. Its first product commit, `f4cdd70ad215`, imports WebMCP ID 2 from the SHA-1 development revision `1c51a2a79dc211c9e74c5a8f381ee67fdbcb7fd7`. The source repository remains archived. KYA uses SHA-256 Git objects, so the old commit IDs and acceptance receipts belong to the source project. All 35 Lean, C, TypeScript and test files were compared byte for byte on import.

The [MIT notice](LICENSE-MIT) accompanies the original work. Both package checks compare the shipped notices against the repository copies. A follow-up check identified a missing verification script in the native archive. Commit `c8c8efa09692` includes that script and verifies all three packaged scripts against their sources. The final acceptance run covers this corrected revision.

## Reproduce the checks

Follow the [build instructions](README.md#build-and-test). Use Linux x86-64 with Git supporting SHA-256 repositories and Node.js 24 for the optional client. Each evidence file records its command, exit code, source revision and output.

| Check | What the result demonstrates |
| --- | --- |
| UAT-01 | Six checked Lean theorems, known answers, ten native scenarios and the reservation demo |
| UAT-02 | 50 client tests and a local HTTP call that succeeds once, then fails on reuse and after cancellation |
| UAT-03 | Independent signing by both clients and one Lean authorization decision point |
| UAT-04 | A fresh npm consumer can import the client, run the guide and use the installed CLI |
| UAT-05 | A verified native archive, both walkthroughs and a restored ledger with 33 events |
| UAT-06 | 64 distinct operations allowed in order, exhaustion on the next request and a verified 68-event audit |
| UAT-07 | A complete Git bundle cloned with the same SHA-256 revision and a clean tree after rebuilding |
| UAT-08 | A native build and release check run entirely from the extracted Linux archive |

GitHub's required `build` job runs the native and client checks on pull requests. Use Anvil's release preflight separately on the proposed release revision. Keep independent assessment, the [deployment checklist](SECURITY.md) and [rollback plan](docs/migration.md) in the release decision.
