// Node compatibility test. The native package has no JavaScript dependency.
import { strict as assert } from 'node:assert';
import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { AgentGate, AgentKey, issueGrant, delegateGrant, present, approve } from '../dist/index.js';

const dir = mkdtempSync(join(tmpdir(), 'webmcp-interop-'));
const binary = resolve('.lake/build/bin/agent-id');
function native(args, input) {
  return JSON.parse(execFileSync(binary, args, {
    input: input ? JSON.stringify(input) : '', encoding: 'utf8', timeout: 15000,
  }));
}

const tenant = 'demo', audience = 'https://tool.example';
const scope = { action: 'reserve', resource: 'invoice:7', method: 'POST' };
const charge = { currency: 'USD', minor: 1705 };
const operation = {
  ...scope, body: Buffer.from([0, 128, 255]), charge,
  contentType: 'application/octet-stream', target: audience + '/invoice/7?revision=2',
};
const op = { ...operation, body: operation.body.toString('base64url') };
const terms = { calls: 1, scopes: [scope], budget: charge };
const root = { ...terms, tenant, audience, principal: 'p1', mission: 'm1', depth: 1, ttl: 120 };
const expiry = Math.floor(Date.now() / 1000) + 1000;
const actors = ['broker', 'planner', 'worker', 'reviewer'].map(s => 'did:web:' + s + '.example');
const roles = ['authority', 'agent', 'agent', 'approver'];
const policy = {
  tenant, audience, authority: actors[0], version: 'first',
  rules: [{ ...scope, approver: actors[3], maxCharge: charge }],
};

try {
  const db = join(dir, 'lean.sqlite');
  const keys = actors.map(name => AgentKey.generate(name));
  const [issuer, planner, worker, reviewer] = keys;
  native(['init', db], policy);
  keys.forEach(({ identity }, i) =>
    native(['enroll', db], { identity, role: roles[i], expiresAt: expiry }));
  const parent = await issueGrant(issuer, { ...root, holder: planner.identity });
  const child = await delegateGrant(planner, parent, { ...terms, holder: worker.identity });
  const request = await present(worker, [parent, child], native(['challenge', db], op), operation);
  const context = native(['review', db], { presentation: request, operation: op });
  assert.equal(context.principal, root.principal);
  const presentation = await approve(reviewer, request, operation);
  const decision = native(['authorize', db], { presentation, operation: op });
  assert.equal(decision.allowed, true);
  native(['audit', db, decision.receipt.hash]);
  console.log('PASS Node delegation, binary operation and approval verified by Lean');

  const paths = actors.map((did, i) => [join(dir, i + '.key'), did]);
  const identities = paths.map(pair => native(['keygen', ...pair]));
  const gate = new AgentGate(join(dir, 'node.sqlite'), policy);
  try {
    identities.forEach((id, i) => gate.enroll(id, roles[i], expiry));
    const top = native(['issue', ...paths[0]], { ...root, holder: identities[1] });
    const leaf = native(['delegate', ...paths[1]], {
      parent: top, terms: { ...terms, holder: identities[2] },
    });
    const proof = native(['present', ...paths[2]], {
      chain: [top, leaf], nonce: gate.challenge(operation), operation: op,
    });
    assert.equal(gate.review(proof, operation).principal, root.principal);
    const approved = native(['approve', ...paths[3]], { presentation: proof, operation: op });
    const result = gate.authorize(approved, operation);
    assert.equal(result.allowed, true, result.reason);
    assert.equal(result.actor.operation, context.operation);
    console.log('PASS Lean delegation and approval accepted through the Node adapter');
  } finally {
    gate.close();
  }
} finally {
  rmSync(dir, { recursive: true, force: true });
}
