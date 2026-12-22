# Optional Node.js 24 SDK

The compatibility package signs grants, delegations, request proofs and approvals with Node's Ed25519 implementation. The Node gate checks signatures against enrolled public keys and computes a separate operation hash. It sends JSON over standard input to the native Lean CLI for policy, liveness, storage and all authorization decisions. Both entry points use the **same native ledger and audit format**.

## Install

Use the [matching kit guide](install.md) for a first installation on Linux. To add the client to an existing Node application, use the verified npm archive and the absolute path to its matching native executable. Signer-only deployments can issue messages without the executable.

```sh
npm install --ignore-scripts ./webmcp-id-2.1.0.tgz
export WEBMCP_AGENT_ID=/absolute/path/to/agent-id
./node_modules/.bin/webmcp-id --help
./node_modules/.bin/webmcp-id doctor
./node_modules/.bin/webmcp-id demo
```

Use the actual absolute path. Alternatively, pass `{ binary: '/absolute/path/to/agent-id' }` as the third argument to `new AgentGate`. In a source checkout the default path is `.lake/build/bin/agent-id` relative to the repository root. The package never searches the current directory or PATH for a command. Keep the path, environment variables and database under administrative control.

`webmcp-id --help`, `webmcp-id doctor --help` and `webmcp-id --version` work without a configured native executable. `doctor` distinguishes path, execution and response problems. For a decision such as `untrusted`, use `"$WEBMCP_AGENT_ID" explain untrusted` for guidance.

For a TypeScript project, install the compiler and Node.js declarations with `npm install --save-dev typescript@5.9 @types/node@24`. If your TypeScript configuration lists `types`, include `node`. The consumer test compiles against those locally installed declarations with strict checking and NodeNext modules.

The demo uses disposable keys and a local HTTP listener. It expects `[200,403,403]` for the initial lookup, repeat request and queued work after cancellation. The signed audience represents the origin that a trusted gateway would route to that handler. Use authenticated transport in production.

## First decision

Run the following ES module after installation. This example uses a private temporary directory and all actors in one process. Use distinct trust domains and a persistent, service-owned directory for real operations.

```js
import { mkdtempSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { AgentGate, AgentKey, issueGrant, present } from 'webmcp-id'

const dir = mkdtempSync(join(tmpdir(), 'webmcp-example-'))
const issuer = AgentKey.generate('did:web:broker.example')
const reader = AgentKey.generate('did:web:agents.example:reader')
const audience = 'https://tool.example'
const tenant = 'accounts'
const scope = { action: 'read', resource: 'invoice:42', method: 'GET' }
const gate = new AgentGate(join(dir, 'gate.sqlite'), {
  authority: issuer.identity.did, tenant, audience, version: 'initial', rules: [scope],
})
try {
  const until = Math.floor(Date.now() / 1000) + 600
  gate.enroll(issuer.identity, 'authority', until)
  gate.enroll(reader.identity, 'agent', until)
  const grant = await issueGrant(issuer, {
    tenant, audience, principal: 'account-7', mission: 'job-52', holder: reader.identity,
    scopes: [scope], ttl: 120, calls: 1,
  })
  const operation = {
    ...scope, target: audience + '/invoices/42',
    contentType: 'application/octet-stream', body: new Uint8Array(),
  }
  const nonce = gate.challenge(operation)
  const request = await present(reader, [grant], nonce, operation)
  // The receiving tool must reconstruct operation independently from the actual request.
  const result = gate.authorize(request, operation)
  if (!result.allowed) throw new Error(result.reason)
  console.log(result.actor.agent, result.receipt.event.id)
  gate.audit(result.receipt.hash)
} finally {
  gate.close()
  rmSync(dir, { recursive: true, force: true })
}
```

## Integrate with a receiving tool

- Use `new AgentGate(absolutePath, policy)` exactly once to create a database. Reopen it using `new AgentGate(absolutePath)`. Opening an existing ledger without a policy is lazy. Check availability explicitly with `gate.audit()`. Keep the enforced policy in the native ledger. Call `gate.updatePolicy(nextPolicy)` for an approved version change.
- Bind `agent.identity` and a role to trusted onboarding evidence. The broker verifies principal consent before calling `issueGrant`. Set a positive depth to permit `delegateGrant(planner, parent, terms)`. Send the full root-to-leaf array to `present`. These helpers only prepare evidence. The receiving gate rechecks the entire chain.
- Supply a `Uint8Array` of the exact consumed body and a canonical HTTPS target. The client converts bytes to unpadded base64url. Use `describe(operation).hash` for a local digest. The [wire profile](profile.md) describes the supported subset and test vector.
- Call `gate.review(request, operation)` before presenting the verified context to an authenticated reviewer. When mandatory, collect a separate `approve(reviewer, request, operation)` signature and send the result to `gate.authorize`. Only an explicit `allowed === true` permits execution. A successful review or `verifySignature` check alone cannot grant access.
- Use `gate.authorizeBatch([{id, presentation, operation}, ...])` for 1–64 distinct request IDs. The full encoded input must fit in 2 MiB. The adapter checks envelope structure and unique IDs before submission. Lean processes each item independently. An unenrolled signer produces a native `untrusted` decision with a receipt while the remaining items retain their own outcomes. Check each returned ID and allow flag separately.
- Before returning any allow, the adapter independently verifies the signatures and matches the actor, operation and receipt references to the submitted proof and grants. If it cannot confirm a response, single authorization returns `unavailable` and batch authorization throws without returning partial results. Do not execute. Reservations may already have committed. [Reconcile by proof digest and business key](reconciliation.md) before retrying.
- Use `gate.keyStatus(kid)`, `gate.withdraw(kind, value)`, `gate.history(after, limit)` and `gate.audit()` for administration. Store checkpoints independently. `gate.audit(expectedHash)` compares the exact current head. `gate.auditFrom({count, checkpoint})` checks an earlier prefix and all later entries. Malformed client input can be refused before any native decision and have no receipt.
- The adapter is synchronous. It spawns the native executable with a ten-second timeout. Use a bounded worker process outside a busy event loop. Limit input before parsing and enforce idempotency at the business boundary.

For managed keys implement the exported `Signer` interface with a public `identity` and `signMessage(bytes)`. Protect access to every signing operation. `AgentKey.backup` produces encrypted PKCS#8. Store a high-entropy passphrase separately and verify the expected key ID after restoration. Native seed files use a different format.

The `webmcp-id/legacy` entry preserves historical identity, statement, manifest and card helpers. Legacy object signatures are labeled `WebMCPObjectSignature`. Automatic resolution and the former metadata-only verification method have been removed. Discovery does not enroll keys or confer permission. See [operational boundaries](../SECURITY.md).
