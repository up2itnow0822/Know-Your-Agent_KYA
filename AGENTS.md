# Know Your Agent (KYA) development

Use the current checkout. Follow Anvil for engineering and goal-bill for the project goal. Read SPEC.md and docs/profile.md before changing the contract.

- Prefer Lean 4.37 for application code. Keep the native C bindings limited to storage, key files and cryptographic primitives. AgentId/Model.lean contains the pure checks and proofs. AgentId/Wire.lean specifies canonical encoding. Issue, Ledger and Gate implement signing, persistent state and decisions.
- Keep the Node 24 client compatible with the Lean gate. Never infer authority from public discovery. One gate controls the authoritative ledger for a tenant and audience. Avoid logging bodies or raw proofs.
- Use fresh private state and real keys. Run make check, make exercise and make release. For compatibility run npm ci --ignore-scripts --no-audit, npm run verify, make interop and npm run test:package sequentially. Packing rebuilds dist.
- Develop on a branch in up2itnow0822/Know-Your-Agent_KYA. Leave the original webmcp-id repository archived. Preserve the WebMCP ID 2 wire identifiers and both license notices. Keep a self-contained bundle of local commits with the release artifacts. Never include private seeds or live databases.
