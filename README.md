# Know Your Agent (KYA)

**Decide whether an AI agent may perform one specific operation right now.** The receiving tool verifies the granting authority, principal, chain of delegation, current worker and exact request. A local ledger enforces cancellation, single use and shared limits across workers.

KYA provides a **Lean 4 library and standalone Linux CLI**. C bindings provide Ed25519 and SHA-256 via libsodium, private seed files and SQLite transactions. The optional [Node.js client](docs/node.md) signs messages and calls the same Lean gate. The native build and executable work independently of Node.

KYA continues WebMCP ID 2. The `agent-id` executable, `webmcp-id` npm package, signed [wire profile](docs/profile.md) and ledger format keep their existing names and behavior. This release candidate is for local evaluation. Independent release assessment remains open.

## Try an approved reservation

Use the [verified Linux x86-64 installation](docs/install.md) to install the native CLI and Node.js 24 client together from one tested kit. It checks the successful `main` build, GitHub's artifact digest and the kit's commit and fixed file checksums before installation. The same guide covers building from source when the Actions artifact has expired.

In the shell where you ran the installation guide, check that both commands report the selected version and try both demos. To start a new shell, see the [installed paths](docs/install.md#install-both-packages-and-check-their-versions).

```sh
"$WEBMCP_AGENT_ID" --version
"$client" --version
"$WEBMCP_AGENT_ID" doctor
"$WEBMCP_AGENT_ID" demo
"$client" doctor
"$client" demo
```

The native demo creates temporary keys and a private ledger. A planner gives a worker a USD 6.00 allowance within a USD 7.00 grant. The tool requires separate approval and caps each operation at USD 5.00. The demo verifies the following decisions and the 11-entry audit history. No money moves. The client demo runs a separate HTTP example that returns 200, 403 and 403.

| Attempt | Decision | Explanation |
| --- | --- | --- |
| Reserve USD 4.00 | `approval` | An independent reviewer must sign |
| Present the reviewed request | `allow` | The tool consumes the challenge and reserves USD 4.00 at both levels |
| Repeat the proof | `challenge` | The challenge has already been consumed |
| Ask for another USD 4.00 | `exhausted` | The worker has USD 2.00 left |
| Submit queued work after cancellation | `withdrawn` | The mission is no longer active |

See the [native guide](docs/native.md) for all commands and a four-role walkthrough. Use `batch` to submit up to 64 independent decisions in order with one process launch. Use `audit-from` to verify that the live chain still contains an earlier checkpoint held outside the ledger.

## Build and test

To build from the source checkout or the extracted Linux archive, use Linux x86-64. On Ubuntu 24.04 install `build-essential binutils ca-certificates curl zstd tar gzip bash jq coreutils diffutils findutils gawk sed libsodium23 libsqlite3-0`. The setup script verifies the official Lean 4.37.0 download against a pinned SHA-256. If the pinned Lean and Lake are already on PATH, skip the first line.

```sh
sh scripts/setup-lean.sh
make check
make release
bash scripts/check-release.sh
```

Use `make demo` for the short exercise. The build writes `.lake/build/bin/agent-id`. The release step creates a stripped executable, archive, licenses and checksum in `.lake/release/`. It uses GCC as the host linker. Set `TOOLCHAIN_ROOT` for both setup and make to choose a separate toolchain directory. Run `make exercise` with Bash, jq and GNU coreutils for a local batch comparison and a closed-ledger recovery drill.

### Verify a complete candidate

From a clean Git checkout with full history, Git with SHA-256 support, Lean 4.37 and Node.js 24, run `make candidate`. It restores the source into a private temporary directory, tests both packages and rebuilds the native archive from its own contents. The output under `.lake/release/candidates/<commit>/` includes the exact archives tested, a Git bundle, the commit ID and checksums. To recover, first compare `COMMIT` with the revision you intended to verify. In that directory run

```sh
sha256sum -c SHA256SUMS
git clone kya.bundle recovered
test "$(git -C recovered rev-parse HEAD)" = "$(cat COMMIT)"
git -C recovered fsck --full
```

Keep the kit in trusted storage. It contains the full history of that revision. For another build of the same commit use a fresh clone. The standalone native archive supports `make release` without Git or Node.js.

## Integrate at the receiving tool

1. **Enroll keys.** A trusted operator verifies the sponsor, role, identifier, key and expiry. Public discovery never grants authority.
2. **Translate consent.** A broker signs a short-lived grant for an authenticated principal, exact permission tuples and a named mission. Further delegation defaults to disabled. Every handoff must reduce the remaining depth and stay within the parent's authority.
3. **Request proof.** Construct the expected operation on the server from trusted routing, the canonical URL including query, exact consumed body, content type and price. Require the worker to sign the grant reference, challenge and operation digest.
4. **Check approval.** Use `preview` to show the verified worker, exact operation and remaining allowance on each grant to an authenticated reviewer. Collect a separate approval for that presentation when required.
5. **Authorize once.** Require successful processing and an explicit `allowed=true` on the matching decision. The gate checks the live policy, withdrawals and every ancestor's allowance in one transaction. The application still owns execution, idempotency and settlement.

For example, a worker with USD 6.00 remaining can still be short on a USD 4.00 request. If another worker spent USD 4.00 from their shared USD 7.00 grant, the parent has only USD 3.00 left. [Preview the proposal](docs/native.md#complete-local-example) to see the parent's USD 1.00 shortfall. A preview reserves nothing. The next decision uses the balances at authorization time.

### Check a worker handover

An active key can belong to a cancelled mission. Use `status` to check a key, `inspect` as a local administrator to check a supplied path, and `preview` to check one proposed operation. The [rotation drill](docs/rotation.md) spends USD 6.00 across two workers and keeps the remaining USD 1.00 limit in force when a key changes.

Every allow commits a reservation independently, including each item in a batch. Execute only after receiving and verifying the corresponding allow. [Reconcile an uncertain outcome](docs/reconciliation.md) before retrying.

### Find a reservation after a lost response

**Before sending a batch**, pipe the exact saved array into `agent-id references`. It returns each item ID and its proof reference in input order, including for reviewer-approved requests. [Save the mapping to your business keys](docs/reconciliation.md#save-the-map-before-submitting-a-batch) before submitting those same bytes. Extraction opens no ledger and grants no permission.

Pause the affected work. Give `agent-id reservations DB` a protected checkpoint and the proof references saved before submission. It verifies the receipt chain and reports any matching allow decision ID through the current head. [Compare that ID with the business record](docs/reconciliation.md#look-up-reservations-at-a-verified-head). The ledger cannot say whether an invoice was paid. A missing match gives no permission to retry.

Lean callers can `import AgentId`. [AgentId/Example.lean](https://github.com/up2itnow0822/Know-Your-Agent_KYA/blob/main/AgentId/Example.lean) demonstrates the API. Nine theorems in [AgentId/Model.lean](https://github.com/up2itnow0822/Know-Your-Agent_KYA/blob/main/AgentId/Model.lean) cover allowance accounting and delegation. A tenth theorem in [AgentId/Batch.lean](https://github.com/up2itnow0822/Know-Your-Agent_KYA/blob/main/AgentId/Batch.lean) covers input ID order during reference extraction. Cryptography, parsing, storage, concurrency, clocks and service integration require separate assurance.

## Deployment boundaries

This is a private Ed25519 compact JWS profile. Use one authoritative local database per tenant and HTTPS origin. Independent databases create independent allowances. The operator supplies identity proofing, authenticated transport, reviewer authentication and protected signers. **The native CLI creates unencrypted seeds.** Use encrypted storage under a private service identity or integrate managed keys through the Lean signer interface. No identity registry, OAuth service or payment network is provisioned.

| Topic | Guide |
| --- | --- |
| Verified native and Node.js installation | [Install one matching kit](docs/install.md) |
| Missing response or uncertain business outcome | [Reconcile a reservation](docs/reconciliation.md) |
| CLI, examples, limits and rotation | [Native operations](docs/native.md) |
| Signed formats and test vector | [Wire profile](docs/profile.md) |
| Deployment and private key handling | [Operations checklist](SECURITY.md) |
| Upgrading from 1.0 | [Migration and rollback](docs/migration.md) |
| Standards and market comparison | [Research and design](docs/research/decision.md) |

For client APIs, follow the [Node.js 24 guide](docs/node.md). Keep `WEBMCP_AGENT_ID` set to the trusted absolute path established during installation. To test from a full source checkout, run `npm ci --ignore-scripts --no-audit`, `npm run verify`, `make interop` and `npm run test:package` in order after the native build.

## Source and licensing

KYA uses the [Apache License 2.0](LICENSE) for new contributions. The WebMCP ID code and documentation imported from the [original project](https://github.com/up2itnow0822/webmcp-id) retain their [MIT license and copyright notice](LICENSE-MIT). Both notices ship in the native and npm archives. See the [release notes](CHANGELOG.md).
