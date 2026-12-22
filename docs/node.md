# Optional Node.js 24 SDK

The compatibility package signs grants, delegations, request proofs and approvals with Node's Ed25519 implementation. The Node gate checks signatures against enrolled public keys and computes a separate operation hash. It sends JSON over standard input to the native Lean CLI for policy, liveness, storage and all authorization decisions. Both entry points use the **same native ledger and audit format**.

## Install

Use the [matching kit guide](install.md) for a first installation on Linux. To add the client to an existing Node application, use the verified npm archive and the absolute path to its matching native executable. Signer-only deployments can issue messages without the executable.

```sh
npm install --ignore-scripts ./webmcp-id-2.2.0.tgz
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

Run the following ES module after installation. This example uses a private temporary directory and all actors in one process. It prints the receiver's selected invoice fields and verified allowance before simulating an independent approval with disposable keys. Use distinct trust domains and a persistent, service-owned directory for real operations.

```js
import { mkdtempSync, rmSync } from 'node:fs'
import { strict as assert } from 'node:assert'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { AgentGate, AgentKey, approve, issueGrant, present } from 'webmcp-id'

const dir = mkdtempSync(join(tmpdir(), 'webmcp-example-'))
const issuer = AgentKey.generate('did:web:broker.example')
const reader = AgentKey.generate('did:web:agents.example:reader')
const reviewer = AgentKey.generate('did:web:staff.example:reviewer')
const audience = 'https://tool.example'
const tenant = 'accounts'
const scope = { action: 'read', resource: 'invoice:42', method: 'GET' }
const gate = new AgentGate(join(dir, 'gate.sqlite'), {
  authority: issuer.identity.did, tenant, audience, version: 'initial',
  rules: [{ ...scope, approver: reviewer.identity.did }],
})
try {
  const until = Math.floor(Date.now() / 1000) + 600
  gate.enroll(issuer.identity, 'authority', until)
  gate.enroll(reader.identity, 'agent', until)
  gate.enroll(reviewer.identity, 'approver', until)
  const grant = await issueGrant(issuer, {
    tenant, audience, principal: 'account-7', mission: 'job-52', holder: reader.identity,
    scopes: [scope], ttl: 120, calls: 1,
  })
  // Receiver-owned business record for the exact routed invoice revision.
  const invoice = { number: 42, account: 'account-7', status: 'awaiting-payment', revision: 1 }
  const operation = {
    ...scope, target: audience + '/invoices/42?revision=1',
    contentType: 'application/octet-stream', body: new Uint8Array(),
  }
  const nonce = gate.challenge(operation)
  const request = await present(reader, [grant], nonce, operation)
  // The receiving tool must reconstruct operation independently from the actual request.
  const preview = gate.preview(request, operation)
  assert.equal(preview.actor.approver, reviewer.identity.did)
  assert.equal(preview.actor.principal, invoice.account)
  assert.equal(operation.resource, 'invoice:' + invoice.number)
  assert.equal(operation.target, audience + '/invoices/' + invoice.number + '?revision=' + invoice.revision)
  assert.equal(preview.balances[0].callsRemaining, 1)
  assert.equal(preview.balances[0].callsShortfall, 0)
  assert.equal(Object.hasOwn(preview.balances[0], 'budget'), false)
  assert.equal(Object.hasOwn(operation, 'charge'), false)
  const display = {
    invoice, action: operation.action, method: operation.method, target: operation.target, charge: 'unpriced',
    mission: preview.actor.mission, principal: preview.actor.principal, worker: preview.actor.agent,
    reviewer: preview.actor.approver, observedAt: preview.observedAt,
    proofExpiresAt: preview.actor.proofExpiresAt, balances: preview.balances,
  }
  // Selected fields for authenticated staff, never tokens or raw request bytes.
  console.log(preview.actor.agent, JSON.stringify(display))
  // Disposable local simulation only, after inspecting the display.
  const approved = await approve(reviewer, request, operation)
  const result = gate.authorize(approved, operation)
  if (!result.allowed) throw new Error(result.reason)
  console.log(result.actor.agent, result.receipt.event.id)
  gate.audit(result.receipt.hash)
  const next = await present(reader, [grant], gate.challenge(operation), operation)
  const exhausted = gate.preview(next, operation)
  assert.equal(exhausted.balances[0].callsRemaining, 0)
  assert.equal(exhausted.balances[0].callsShortfall, 1)
  assert.equal(Object.hasOwn(exhausted.balances[0], 'budget'), false)
} finally {
  gate.close()
  rmSync(dir, { recursive: true, force: true })
}
```

## Integrate with a receiving tool

- Use `new AgentGate(absolutePath, policy)` exactly once to create a database. Reopen it using `new AgentGate(absolutePath)`. Opening an existing ledger without a policy is lazy. Check availability explicitly with `gate.audit()`. Keep the enforced policy in the native ledger. Call `gate.updatePolicy(nextPolicy)` for an approved version change.
- Bind `agent.identity` and a role to trusted onboarding evidence. The broker verifies principal consent before calling `issueGrant`. Set a positive depth to permit `delegateGrant(planner, parent, terms)`. Send the full root-to-leaf array to `present`. These helpers only prepare evidence. The receiving gate rechecks the entire chain.
- Supply a `Uint8Array` of the exact consumed body and a canonical HTTPS target. The client converts bytes to unpadded base64url. Use `describe(operation).hash` for a local digest. The [wire profile](profile.md) describes the supported subset and test vector.
- Call the typed `gate.preview(request, operation)` with the trusted receiver operation and a presentation with no attached approval. Send selected invoice business fields, revision, exact charge or explicit unpriced status, verified worker and reviewer, expiry and balances only to authenticated staff. Keep tokens and raw bodies out of logs. Confirm the displayed business fields against the actual request and receiver-owned records. `gate.review(request, operation)` remains available for context alone.
- Use `gate.authorizeBatch([{id, presentation, operation}, ...])` for 1–64 distinct request IDs. The full encoded input must fit in 2 MiB. The adapter checks envelope structure and unique IDs before submission. Lean processes each item independently. An unenrolled signer produces a native `untrusted` decision with a receipt while the remaining items retain their own outcomes. Check each returned ID and allow flag separately.
- Before returning any allow, the adapter independently verifies the signatures and matches the actor, operation and receipt references to the submitted proof and grants. If it cannot confirm a response, single authorization returns `unavailable` and batch authorization throws without returning partial results. Do not execute. Reservations may already have committed. [Reconcile by proof digest and business key](reconciliation.md) before retrying.
- Use `gate.keyStatus(kid)`, `gate.withdraw(kind, value)`, `gate.history(after, limit)` and `gate.audit()` for administration. Store checkpoints independently. `gate.audit(expectedHash)` compares the exact current head. `gate.auditFrom({count, checkpoint})` checks an earlier prefix and all later entries. Malformed client input can be refused before any native decision and have no receipt.
- The adapter is synchronous. It spawns the native executable with a ten-second timeout. Use a bounded worker process outside a busy event loop. Limit input before parsing and enforce idempotency at the business boundary.

Preview returns `{ observedAt, proofRef, actor, balances }` from one verified native transaction without reserving authority. `observedAt` is Unix seconds, `proofRef` is the invocation digest and `actor` is the existing `Actor` type. Each root-to-leaf balance contains `grantRef`, holder DID, `callsRemaining`, `callsShortfall` of zero or one and optional `budget` with `currency`, `remainingMinor` and `shortfallMinor`. Dynamic exhaustion still returns balances. Static policy, challenge, cancellation and other eligibility failures return no rows and leave execution paused. Show each link separately because siblings may share its allowance. Do not sum the rows. Another worker may spend capacity before authorization.

The example uses an unpriced operation and an unfunded grant. Its second preview distinguishes zero calls remaining from an omitted budget. A funded parent still shows its budget for an unpriced operation. Even with `remainingMinor: 0`, the monetary shortfall for a free operation is zero. Check the call limit separately. Preview grants no permission and creates no approval. `proofExpiresAt` is only an upper bound because a challenge or enrolled key may expire sooner.

In the receiving staff service, authenticate the reviewer independently and accept an explicit choice to approve this action, request a change, or decline. Only approval signs with `approve(reviewer, request, operation)`. A change to a bound field requires a new operation, challenge, proof and preview. Decline or cancellation never signs, and cancellation should apply the appropriate withdrawal. The local example simulates only the approval choice. At execution call `gate.authorize` again with the signed presentation and trusted operation. Only `allowed === true` permits the effect.

For managed keys implement the exported `Signer` interface with a public `identity` and `signMessage(bytes)`. Protect access to every signing operation. `AgentKey.backup` produces encrypted PKCS#8. Store a high-entropy passphrase separately and verify the expected key ID after restoration. Native seed files use a different format.

The `webmcp-id/legacy` entry preserves historical identity, statement, manifest and card helpers. Legacy object signatures are labeled `WebMCPObjectSignature`. Automatic resolution and the former metadata-only verification method have been removed. Discovery does not enroll keys or confer permission. See [operational boundaries](../SECURITY.md).
