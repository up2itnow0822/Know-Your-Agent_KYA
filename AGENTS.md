# Know Your Agent (KYA) development

Use the current checkout. Follow Anvil for engineering and goal-bill for the project goal. Read SPEC.md and docs/profile.md before changing the contract.

- Prefer Lean 4.37 for application code. Keep the native C bindings limited to storage, key files and cryptographic primitives. AgentId/Model.lean contains the pure checks and proofs. AgentId/Wire.lean specifies canonical encoding. Issue, Ledger and Gate implement signing, persistent state and decisions.
- Keep the Node 24 client compatible with the Lean gate. Never infer authority from public discovery. One gate controls the authoritative ledger for a tenant and audience. Avoid logging bodies or raw proofs.
- Use fresh private state and real keys. Run make check, make exercise and make release. For compatibility run npm ci --ignore-scripts --no-audit, npm run verify, make interop and npm run test:package sequentially. Packing rebuilds dist.
- Keep `agent-id --version`, `webmcp-id --version`, the two package manifests and the installation examples in sync. Use `make candidate` for the paired install and recovery drill. Do not relink a native executable while a client test is using that path.
- Develop on a branch in up2itnow0822/Know-Your-Agent_KYA. Leave the original webmcp-id repository archived. Preserve the WebMCP ID 2 wire identifiers and both license notices. Keep a self-contained bundle of local commits with the release artifacts. Never include private seeds or live databases.

## Child DOX Index

Read the applicable contracts before editing and update them when the workflow changes. The root owns the CLI entry point, Makefile, CI, requirements and release decisions. Use `make candidate` in a clean, full SHA-256 checkout to verify both packages and retain a restorable source snapshot. Follow the [independent assessment requirements](WORKFLOW.md#independent-assessment) for the exact proposed release commit. Hosted Daybreak listed KYA but could not resolve it. The cause of that failure and Daybreak’s coverage of KYA’s source languages remain unconfirmed.

- [AgentId/AGENTS.md](AgentId/AGENTS.md) covers the Lean model, proofs, ledger and gate.
- [native/AGENTS.md](native/AGENTS.md) covers the C bindings.
- [src/AGENTS.md](src/AGENTS.md) covers Node.js and legacy exports.
- [tests/AGENTS.md](tests/AGENTS.md) covers the client tests.
- [scripts/AGENTS.md](scripts/AGENTS.md) covers build, packaging and recovery checks.
- [docs/AGENTS.md](docs/AGENTS.md) covers the wire profile, executable guides, research and migration.
- [uat/AGENTS.md](uat/AGENTS.md) covers acceptance records and evidence.
