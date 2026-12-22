# Know Your Agent release verification

KYA 2.5.0 is for local evaluation. Its [acceptance contract](SPEC.md) adds pre-submission reference extraction, rejection of ambiguous recovery maps and an approved batch exercise to the first 24 requirements. Check the [Anvil acceptance log](uat/UAT-LOG.md) for the tested revision. Release clearance remains open pending an independent security assessment.

## Source continuity

KYA starts from the Apache-2.0 repository's initial commit. Its first product commit, `f4cdd70ad215`, imports WebMCP ID 2 from the SHA-1 development revision `1c51a2a79dc211c9e74c5a8f381ee67fdbcb7fd7`. The source repository remains archived. KYA uses SHA-256 Git objects, so the old commit IDs and acceptance receipts belong to the source project. All 35 Lean, C, TypeScript and test files were compared byte for byte on import.

The [MIT notice](LICENSE-MIT) accompanies the original work. Both package checks compare the shipped notices against the repository copies. A follow-up check identified a missing verification script in the native archive. Commit `c8c8efa09692` includes that script and verifies all three packaged scripts against their sources.

The first local candidate run under x86-64 emulation exceeded the 60-second challenge window during serial batch preparation. Commit `1f4f4ae5475d` uses four workers to prepare inputs and one ordered batch to make decisions. The ledger preserves the failures and the eight fresh passes on that revision. Both the offline run and [GitHub build](https://github.com/up2itnow0822/Know-Your-Agent_KYA/actions/runs/49454551108) produced recoverable source bundles with the same tree and byte-identical npm packages.

## Reproduce the checks

After a failed journey, record the failure and its original evidence. Commit the correction, record the fix in Anvil and commit the updated ledger before rebuilding. Capture `make candidate` as the first Anvil journey from that clean revision. Start the discovery exercise below while the candidate builds. Anvil requires evidence captured after the latest recorded fix. Keep tracked files unchanged until all captures finish.

Follow the [build instructions](README.md#build-and-test). Use Linux x86-64 with Git supporting SHA-256 repositories and Node.js 24 for the optional client. Each evidence file records its command, exit code, source revision and output.

| Check | What the result demonstrates |
| --- | --- |
| UAT-01 | Ten checked Lean theorems, known answers, seventeen native scenarios and the reservation demo. Verify ID order, two approved references and both actual allow receipts. Keep checks for shared limits, withdrawals and a failed terminal check after an early match |
| UAT-02 | Client tests including invocation matching, remaining amounts, absent funding, receipt ordering and mixed decisions. Then exercise an HTTP request, reuse and cancellation |
| UAT-03 | Independent signing by both clients and one Lean authorization decision point |
| UAT-04 | A fresh npm consumer can import the client, run the review example, inspect both CLIs and get setup and decision guidance |
| UAT-05 | A verified native archive, a proof reference traced from preview through approval and reservation, a refused replay, a shared shortfall, restoration at event 29, continuity through event 33 and a handover |
| UAT-06 | All 64 saved references match their respective receipts in order. Oversized, repeated and malformed inputs produce no partial list. Check exhaustion on the next request and verify 68 events |
| UAT-07 | A complete Git bundle cloned with the same SHA-256 revision and a clean tree after rebuilding |
| UAT-08 | A native build and release check run entirely from the extracted Linux archive |
| UAT-09 | An empty-cache failure, clean retry from the same kit, duplicate refusal, installed README examples, reconciliation, rotation and offline client reinstall |
| UAT-10 | The concurrent candidate clone stays outside the checkout and both Vitest discovery modes see exactly the three tracked test suites |
| UAT-11 | The standalone packaged rotation rehearsal verifies old and replacement key IDs, surviving shared limits, cancellation, the audit head and both queued decisions |
| UAT-12 | The guide rejects missing, wrong and duplicate IDs before submission. It saves an approved batch with shuffled business keys, recovers from the discarded response with that exact map and checks the results against history and separate booking records |

For clarity, older summaries of UAT-05 described the ledger as restored with 33 events. In [the exercise](scripts/exercise.sh) the copy has 29 events when restored. Two refusals, a cancellation and another refusal extend it to 33. The earlier transcripts and summaries are preserved.

For UAT-12 run `bash scripts/check-reconciliation.sh .lake/release/agent-id` after `make release`. The script runs both published preparation and recovery blocks with a disposable reviewer, a private ledger and simulated business records. It also preserves the checkpoint on retry after an incomplete report. No external booking is created.

For UAT-11 run `bash scripts/check-rotation.sh` after `make release`. The kit and archive tests also run the drill. Its identities are local and disposable. Real operators must handle the original grants and inspection reports privately.

For UAT-10, run `make release` first to provide the stable packaged executable. While `make candidate` runs, open a second Bash shell at the checkout root and export `SOURCE_COPY` with the absolute path of the candidate's temporary `restored` clone. Run the transcript body from `set -euo pipefail` through the line ending in `npm test` as one Bash script. Omit the transcript prefix `COMMAND: bash -ec`, which loses argument quoting. The script checks the clone's commit and location before comparing the tracked and discovered suites.

In the first 2.1.0 run on `401dee33e02e`, the complete kit passed but a separate receipt test took 20.834 seconds during two concurrent native builds. The comparison reread the same public pins on each assertion. On `762de540c5f0` it reads each pin once per fixture. The 20-second test deadline and the assertions are unchanged.

After an interrupted npm install blocked a retry, `f39cc889db29` added staging and a failed first attempt to UAT-09. The installer derives the package version from the selected trusted revision. For a retained kit, pass its directory and trusted commit to `bash scripts/check-install.sh` from a checkout containing that commit. This local test starts with verified archives. The GitHub download instructions in [the install guide](docs/install.md) additionally require a successful main build and an authenticated artifact digest.

In the first 2.3.0 discovery exercise on `03285d54fa9d`, both modes found the expected suites. The preview test combined proof substitutions, sibling spending and response verification. It took 20.177 seconds under concurrent builds. The proof substitutions now use a separate fixture. Direct confirmation checks use the identities from that fixture's successful enrollments. The public adapter still reopens the ledger and resolves its own pins. The public refusals and the later successful calls use the same proposals. Each test keeps the 20-second limit.

## Candidate recovery

The required GitHub `build` job runs `make candidate` on Linux x86-64 with full Git history. On pull requests GitHub tests the merge revision. On pushes to main it tests the resulting commit. Each successful run retains a kit for 14 days. Use the [recovery instructions](README.md#verify-a-complete-candidate) and keep a separate copy for long-term retention.

- `make source-bundle` verifies a full Git history in a fresh clone and stores it in `.lake/release/source/<commit>/`. Review what has been committed before sharing history. Filename checks cover common key and database extensions only.
- `make candidate` runs the native and client checks in a clone outside the checkout. It runs `scripts/check-maximum-batch.sh` on the packaged CLI, `scripts/check-rebuild.sh` in a fresh extraction and the npm consumer test with the stripped executable. Before retaining the kit it runs the [installation guide](docs/install.md) against both tested archives. Repeat that last step in the clean product checkout with `bash scripts/check-install.sh`.
- For offline reproduction, prime npm's cache with the lockfile and a fresh consumer install including TypeScript and Node.js types. A lockfile-only install can leave the consumer without registry metadata.

Use Anvil's release preflight separately on the proposed release revision. Keep independent assessment, the [deployment checklist](SECURITY.md) and [rollback plan](docs/migration.md) in the release decision.

## Independent assessment

The proposed **release commit** needs its own completed independent assessment. Record its full 64-character Git ID and the source tree reviewed. The earlier product revision in the acceptance ledger identifies the functional test run. A pull request also has its own head and GitHub tests a temporary merge. None of those IDs substitutes for the revision selected for release.

The independent report should identify the reviewer or service, completion date, included and excluded paths, limitations and findings. Establish coverage for Lean, the native C bindings and TypeScript explicitly. Identify any coverage gaps and resolve them before release. Keep sensitive details private. Document each finding's disposition, verify fixes on the resulting revision, and check the matching Anvil security receipt and all six release gates. A PR approval, quality check or proof of a pure function cannot supply this evidence.

### What earlier attempts established

Hosted Daybreak listed KYA but could not resolve it. GitHub served the SHA-256 commits through its API and Git protocol. A separate SHA-1 client reported `mismatched algorithms`. The hosted Codex review on PR 2 reported that GitHub commit `353f068d7530` did not exist. The review on PR 3 also failed. Related client reports include [65613](https://github.com/openai/codex/issues/65613) and [65773](https://github.com/openai/codex/issues/65773). The service's cause and its coverage of Lean remain unconfirmed.

A local Codex Security CLI 0.13.0 dry run and mock on `2177927f4f2e` recorded the target revision. Neither produced an independent assessment. No current release assessment is recorded.
