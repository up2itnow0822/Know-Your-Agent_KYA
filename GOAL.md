<!-- ue:goal v1 -->
# Goal: Know Your Agent

**Status:** blocked
**Phase:** build
**Current version:** v2.5.0
**Empty review rounds:** 0
**Next review:** none
**Schedule reviews:** no
**Set:** 2026-12-14

## Objective

Give a receiving tool an enforceable answer to three questions. Which agent is calling, who granted it authority and does that authority still cover this exact action?

## Market map

Directories identify sponsors, workload identity binds keys to running software and access tokens carry permissions. A delegated tool also needs proof tied to a single operation and a current view of spending and cancellation across workers. See the [market comparison](docs/research/market.md) and [design decision](docs/research/decision.md).

The [OPA CLI](https://www.openpolicyagent.org/docs/cli#eval) exposes explanations alongside decisions. [MCP elicitation](https://modelcontextprotocol.io/specification/2026-07-28/client/elicitation) distinguishes the start of an interaction from its completion. Our local trials exposed two related needs. Explain a refusal without opening the ledger, and show exactly how to distinguish an authorization reservation from a completed business action.

The [22 December review of operator workflows](docs/research/identity-lifecycle.md#shared-budgets-and-review-decisions) compared Azure API Management shared counters with human approval in the OpenAI Agents SDK and LangChain. The receiving tool needs to show the exact business operation and where a shared limit applies, without reserving capacity just to display a proposal.

The [worker retirement review](docs/research/identity-lifecycle.md#which-work-stops-when-a-key-retires) compared Microsoft Entra administration, SPIFFE updates and provider revocation in Auth0. The gate can explain the signed path a broker supplies. The broker remains responsible for finding outstanding grants, and each provider controls its own credentials.

The [recovery workflow review](docs/research/identity-lifecycle.md#from-a-lost-decision-to-a-business-record) compared decision IDs in OPA, event lookup in CloudTrail, and the separate request and idempotency keys in Stripe. The receiving tool needs a way to match a saved proof to a prior allow even when the response never arrived. Only the business application can confirm that the effect committed.

The [pre-submission review](docs/research/identity-lifecycle.md#before-the-response-can-go-missing) compared Microsoft Graph batch IDs, Amazon SQS request entries and Google AIP-155. A stable business key and one submitted proof answer different questions. Save their association before sending.

## Assumptions

Linux x86-64 is the native target. The optional Node client shares the same Lean decision point. Each tenant and origin has one authoritative ledger. Operators provide identity proofing, authenticated transport, consent, key custody and downstream execution.

The exercises use disposable local identities, a private ledger and the packaged binaries. They measure the evaluation workflow. There is no production usage sample.

## Versions

### v2.5.0 · save a recovery map before submission (local evaluation)

- [x] UAT-01 on `2ec7f43f7aa4` verified ten Lean theorems including exact ID order on successful extraction. Two approved references matched the committed receipts. Adding approval preserved the invocation reference.
- [x] UAT-06 matched all 64 references to their own receipts. Invalid inputs produced no partial list. UAT-01 also exercised independent batch decisions for a repeated proof.
- [x] UAT-12 rejected missing, wrong and duplicate IDs. The guide joined a shuffled map by ID and discarded the response to two reviewer-approved requests. The saved file identified one reservation and one request without a matching allow through the verified head.
- [x] UAT-05 compared preview, signed request and allow receipt. UAT-08 rebuilt the native archive and UAT-09 repeated the operator procedures on the installed kit.
- [ ] Obtain independent release assessment evidence, address any findings and pass all six Anvil gates.

### v2.4.0 · match missing responses to verified reservations (local evaluation)

- [x] Query up to 64 distinct proof references in input order. UAT-01 on `db156b29cec0` matched the same allow using checkpoints before and at its receipt, returned an explicit no-match for a second proof and exercised 64 inputs. The separate operator trial in the work log matched two allows on opposite sides of checkpoint 504.
- [x] Withhold invalid or ambiguous results. UAT-01 and UAT-12 rejected invalid inputs, duplicate matches and failed terminal verification. The audit head, live challenge and usage were preserved.
- [x] Distinguish an approval refusal, an allowed reservation and a refused replay. UAT-05 verified the three receipts, original balances and unchanged audit head across signing.
- [x] Verify the published incident procedure against independent history and business records. UAT-05 exercised packaged recovery, UAT-08 rebuilt the archive, UAT-09 checked the installed guide and UAT-12 verified the failed lookup and retry against a separate booking record.
- [ ] Obtain independent release assessment evidence, address any findings and pass all six Anvil gates.

### v2.3.0 · inspect a handover without acting as the worker (local evaluation)

- [x] Verify the supplied grant path without a worker proof. UAT-01 on `167b9e577db2` checked every link, the final enrollment and expiry.
- [x] Attribute withdrawals to their first affected grant and preserve prior usage and history. UAT-01 checked nine Lean theorems including the accounting identity for valid usage. UAT-11 verified that inspection preserved the audit head.
- [x] Retire before reconciling, preserve the surviving parent and replace the worker. UAT-01 persisted a single allow for the remaining dollar. UAT-05, UAT-09 and UAT-11 checked both queued denials.
- [x] Verify the native rebuild and both clients in UAT-04 through UAT-09. The installer also passed a separate exercise against the retained 2.1 kit at `ec92a2db50cc`.
- [ ] Obtain independent release assessment evidence, address any findings and pass all six Anvil gates.

### v2.2.0 · review an exact operation before approving it (local evaluation)

- [x] Show the verified actor, invocation, observation time, calls, funds and shortfalls on each grant. UAT-01 and UAT-02 identified the limiting grant after sibling spending on `b7df960d5d22`.
- [x] Preserve live challenges, usage and history during preview. UAT-01 checked eight Lean theorems, expiry cleanup and a new decision after intervening use.
- [x] Verify the proposal against the signed proof and trusted operation. UAT-02 passed 65 client tests, including a different invocation, reordered rows, absent funding and a fully spent grant.
- [x] Install both packages, exercise the two approval walkthroughs with disposable identities and rebuild the native archive. UAT-04 through UAT-09 passed, including a clean retry after an interrupted installation and an offline client reinstall.
- [ ] Obtain independent release assessment evidence, address any findings and pass all six Anvil gates.

### v2.1.0 · verifiable decisions and recovery (local evaluation)

- [x] Return each native decision in a mixed Node batch and verify every allow against the submitted request. UAT-02 verified ordered receipts and 62 client tests on `f39cc889db29`.
- [x] Explain setup failures and all refusal reasons without reading a request. UAT-04 checked help, usage and version on both CLIs, all 12 native denial explanations and the Node setup diagnostics.
- [x] Reconcile a discarded response against a protected checkpoint and an independent business record. The packaged UAT-05 drill confirmed an earlier booking and paused both affected requests.
- [x] Install both archives for the selected revision. UAT-07 and UAT-09 confirmed a clean retry after a failed download, preserved an existing installation, ran the installed README examples and reinstalled the client offline.
- [x] Run the candidate build alongside ordinary test discovery. UAT-10 found two tracked suites in both discovery modes. All 62 tests passed once.
- [ ] Obtain independent release assessment evidence, address any findings and pass all six Anvil gates.

### v2.0.0 · local evaluation

- [x] Specify the trust model and the first [eleven acceptance requirements](SPEC.md).
- [x] Prove delegation and debit properties and exercise the full authorization flow with temporary identities.
- [x] Test concurrent use, shared limits, cancellation, ordered batches and recovery.
- [x] Install both packages, run the HTTP demo and exchange signed operations in both directions.
- [x] Restore the source from a standalone bundle and rebuild in a clean checkout.
- [x] Retain the tested Linux and npm archives with the matching source history and verify recovery using `make candidate`.
- [ ] Obtain independent release assessment evidence, address any findings and pass all six Anvil gates.

See the [acceptance record](uat/UAT-LOG.md) and [workflow](WORKFLOW.md).

## Blockers

A current security assessment receipt is required for release. Operator readiness also requires a deployment-specific review of the [operating boundaries](SECURITY.md).

Hosted Daybreak could list the repository but could not resolve it for assessment. The cause and language coverage remain unconfirmed. The [release decision](WORKFLOW.md#independent-assessment) needs a completed independent assessment of the proposed commit covering Lean, C and TypeScript, resolution of any findings and a matching Anvil receipt.

## Review log

The KYA import retained the WebMCP ID 2 contract. A SHA-256 Git history required new evidence associated with KYA's own source revision.

The first build produced no downloadable artifacts and the recovery exercise discarded its temporary bundle. Keep the tested packages and matching source together. Verify the batch limit and archive rebuild in every candidate build.

- 2026-12-22 — Local evaluation of `39272ad5f405`. One unenrolled signer aborted a Node batch that Lean resolved as two independent decisions. Help attempted to read input or load the gate. A concurrent candidate build doubled discovery from 50 to 100 tests. Two different-model reviews also identified missing steps for installing a matched kit and reconciling a lost response. These observations informed v2.1.0. Release assessment remains open.

- 2026-12-22 — In a two-worker evaluation of 2.1.0, the first worker spent USD 4.00 from a USD 7.00 shared grant. A USD 3.00 request by that worker and a USD 4.00 request by its sibling both returned `exhausted`. Only the first worker lacked funds at its own level. The sibling could still spend USD 3.00. A reviewer needed the limiting grant before approving the operation. Select a verified, non-reserving snapshot of this specific proposal for 2.2.0.

- 2026-12-22 — A local 2.2.0 trial retired a worker after two siblings spent USD 4.00 and USD 2.00 from the same USD 7.00 parent. Retirement blocked the old presentation. A replacement key had a new USD 6.00 child but only USD 1.00 remained at the parent. Mission cancellation later blocked that replacement without disabling its key. Key status and event history alone could not tell an operator what remained. Select a private inspection of supplied broker records and a rehearsal of the handover for 2.3.0.

- 2026-12-22 — A 2.3.0 operator needed three ledger commands and 11 jq invocations to correlate two missing responses through a protected checkpoint. The other trial printed `true` for an allowed reservation and again for a refused replay. Select a single verified lookup and a walkthrough that identifies each decision. Keep execution and business recovery external.

- 2026-12-22 — A first-time operator ran both packaged recovery exercises on 2.4.0. Preparing two approved batch items exposed a separate problem. The integrator needed custom extraction and digest conversion before the published recipe could start. Preview correctly rejected the approved items. After reconstructing both references by hand, the integrator recovered the two allows from the lost response. Select a local reference extractor and an executable pre-submission procedure for 2.5.0.

## Work log

- 2026-12-15 — Imported the Lean gate and compatible client. Verified seven acceptance journeys, including a fresh install and recovery of the complete source history.
- 2026-12-15 — Included the release check in the native package and added an eighth test to rebuild from the extracted archive.
- 2026-12-15 — Restored the downloaded [Linux build](https://github.com/up2itnow0822/Know-Your-Agent_KYA/actions/runs/49454551108) and verified both packages. Repeated all eight journeys offline on `1f4f4ae5475d` after fixing the batch test timing. Release assessment remains open.
- 2026-12-15 — GitHub resolved `2177927f4f2e` through its API and Git protocol. A separate SHA-1 client failed with `mismatched algorithms`. The local dry run and mock recorded the full SHA-256 revision. Bill planned to obtain an independent result locally. These observations establish neither the vendor cause nor a completed assessment.
- 2026-12-22 — Reviewed the proposed changes and implementation with separate models. Added receipt correlation, duplicate and out-of-order checks, installed guidance and a lost-response drill. A receipt comparison timed out during simultaneous builds. Reusing the actual enrolled public pins within each fixture resolved the failure without extending the limit.
- 2026-12-22 — Anvil passed all ten local journeys covering 15 requirements on `762de540c5f0`. The complete kit and a separate rebuild from the Linux archive both passed. Independent release assessment remains open.
- 2026-12-22 — A further model critique identified two installation gaps. GitHub returned 2.0.0 for the then-current main revision while the guide assumed 2.1.0. An offline download with an empty cache left a partial directory that blocked a second attempt. Read the version from the trusted revision and stage both packages before publishing the local directory. The targeted retry, duplicate and installed README commands passed on a retained 2.1.0 kit.
- 2026-12-22 — Verified revision selection with the authenticated GitHub API. Anvil rechecked all ten journeys on `f39cc889db29` after updating the installer and exercises. All 15 requirements have evidence. The independent release assessment is outstanding.
- 2026-12-22 — Confirmed the merged [KYA 2.1.0 main build](https://github.com/up2itnow0822/Know-Your-Agent_KYA/actions/runs/50969863771) at `ec92a2db50cc`. The downloaded kit matched GitHub’s digest. Restored the source, compared the npm archive to the local candidate and ran the installed demos and recovery.
- 2026-12-22 — Reviewed the allowance proposal and implementation with a separate model. Added the exact invocation digest, explicit handling of unfunded and fully spent grants, and tests of stale decisions and expiry cleanup. The local preview build passed eight Lean proofs, 12 native scenarios, 65 client tests, the two-way interoperability exercise and installed walkthroughs.
- 2026-12-22 — Anvil verified all ten journeys and all 18 requirements on `b7df960d5d22`. The concurrent build exposed only the three tracked suites. The 64-request trial produced 64 distinct receipts and the next request was denied. Independent release assessment remains open.
- 2026-12-22 — Confirmed the merged [KYA 2.2.0 main build](https://github.com/up2itnow0822/Know-Your-Agent_KYA/actions/runs/50973098088) at `4f1c1a093bbe`. The downloaded kit matched GitHub’s digest. Restored the source, compared the npm archive to the local candidate and ran the installed demos and recovery.
- 2026-12-22 — A different-model review identified a race between reading the old counters and retiring the previous key. The rotation drill now retires the key, inspects the stopped path and derives replacement limits from the remaining consent. The first local run verified the unchanged parent and audit head and denied both queued approvals. Separate operator trials checked 16 inspections across four audit checkpoints, then confirmed that a replacement could reserve the last shared dollar. That successful handover is now a native regression test.
- 2026-12-22 — Both discovery modes found the three tracked suites on `03285d54fa9d`, but one preview test exceeded its limit by 177 ms. A separate model caught a loss of same-request coverage in the first proposed split. Kept both refusals beside successful reuse and checked the two proof substitutions in a fresh fixture. All four focused preview tests passed with the original deadlines.
- 2026-12-22 — All 66 tests and both discovery modes passed on `d07b7ff9db5d`. The fix was recorded in Anvil after the rerun. Anvil required later evidence, so the original transcripts were set aside before repeating the checks from a clean commit containing the fix record.
- 2026-12-22 — Rebuilt the candidate and repeated all 11 Anvil journeys on `167b9e577db2`. All 21 requirements have evidence. During the new build both discovery modes matched the same three tracked suites and all 66 tests passed. Independent assessment remains outstanding.
- 2026-12-22 — Confirmed the merged [KYA 2.3.0 main build](https://github.com/up2itnow0822/Know-Your-Agent_KYA/actions/runs/50979317409) at `592e0ee285e2`. The downloaded kit matched GitHub’s digest. Restored the source, compared the npm archive to the local candidate and ran the installed demos and recovery.
- 2026-12-22 — A separate model reviewed the design and implementation. The lookup checks the full history through the terminal receipt. The exercise saves the checkpoint used for each report, identifies failed attempts privately and matches results with business records without retrying work. A separate operator exercise with the local 2.4.0 archive returned matches at sequences 1005 and 4 in requested order across a protected checkpoint at 504. Independent history pages confirmed both IDs and the same audit head.
- 2026-12-22 — All 12 local journeys passed for `3b8336142b15` across 24 requirements. A second model confirmed that the root contributor guide overstated what the hosted Daybreak failure established. Preserved the results for that revision.
- 2026-12-22 — Repeated all 12 journeys on `db156b29cec0` after correcting the contributor guide. The 24 requirements have fresh evidence, including nine Lean theorems, 16 native scenarios, 66 client tests and both installed recovery exercises. A first-time operator verified the packaged handover and reconciliation guides. An integrator with a ready approved batch had to write custom code to convert proof digests before submission. Independent release assessment remains outstanding.
- 2026-12-22 — Confirmed the merged [KYA 2.4.0 main build](https://github.com/up2itnow0822/Know-Your-Agent_KYA/actions/runs/50984759937) at `6b053dff0bfd`. The downloaded kit matched GitHub’s digest. Restored the source, compared the npm archive to the local candidate and ran the installed demos and recovery.
- 2026-12-22 — A second model reviewed the extraction contract and implementation. It identified the need for a map with the right length and a wrong ID, plus direct use of the saved file in recovery. Added both checks and ran the procedure on two approved requests with a shuffled business-key list. A separate 64-item run matched every reference to its corresponding allow receipt. The integrator repeated the 2.4.0 task using the staged 2.5.0 archive and the published preparation block. The service still supplied its business keys, but the integrator needed no manual digest conversion. The recovered booking statuses agreed with verified history.
- 2026-12-22 — Anvil passed all 12 local journeys covering 27 requirements on `2ec7f43f7aa4`. Lean checked ten theorems. All 17 native scenarios, 66 client tests and the packaged recovery and rotation exercises passed. No production rollout or empty operating review took place. Resume release review when an independent assessment of Lean, C and TypeScript is available for the proposed release commit.
