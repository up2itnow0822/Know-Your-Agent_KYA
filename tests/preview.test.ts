import { createHash } from 'node:crypto';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, it } from 'vitest';
import { checkPreview } from '../src/confirmation.js';
import {
  AgentGate, AgentKey, approve, delegateGrant, describe, issueGrant, keyId, present, verifySignature,
  type Identity, type Operation, type Policy, type Preview, type Scope,
} from '../src/index.js';
import { unpack } from '../src/wire.js';

const tenant = 'preview', audience = 'https://invoices.example';
const paid: Scope = { action: 'reserve', resource: 'invoice:42', method: 'POST' };
const free: Scope = { action: 'view', resource: 'invoice:42', method: 'GET' };
const usd = (minor: number) => ({ currency: 'USD', minor });
const op: Operation = {
  ...paid, target: audience + '/42?revision=1', contentType: 'application/octet-stream',
  body: Buffer.from([0, 255, 42]), charge: usd(400),
};
const broker = AgentKey.generate('did:web:broker.example');
const planner = AgentKey.generate('did:web:planner.example');
const workerA = AgentKey.generate('did:web:worker-a.example');
const workerB = AgentKey.generate('did:web:worker-b.example');
const reviewer = AgentKey.generate('did:web:reviewer.example');
const policy: Policy = {
  tenant, audience, authority: broker.identity.did, version: 'first',
  rules: [{ ...paid, maxCharge: usd(500), approver: reviewer.identity.did }, free],
};
const root = { tenant, audience, principal: 'account-7', mission: 'job-42', holder: planner.identity, depth: 1 };
const reference = (raw: string) => createHash('sha256').update(raw).digest('base64url');

async function withGate(test: (gate: AgentGate, resolvePin: (kid: string) => Identity) => Promise<void>) {
  const directory = mkdtempSync(join(tmpdir(), 'kya-preview-'));
  try {
    const path = join(directory, 'ledger.sqlite');
    const initial = new AgentGate(path, policy);
    const pins = new Map<string, Identity>();
    try {
      const expiry = Math.floor(Date.now() / 1000) + 600;
      for (const [key, role] of [
        [broker, 'authority'], [planner, 'agent'], [workerA, 'agent'], [workerB, 'agent'], [reviewer, 'approver'],
      ] as const) {
        pins.set(initial.enroll(key.identity, role, expiry), key.identity);
      }
    } finally { initial.close(); }
    // Only direct confirmation assertions use the enrolled identities. The reopened
    // adapter still resolves every public key through its own native commands.
    const resolvePin = (kid: string) => {
      const identity = pins.get(kid);
      if (!identity) throw new Error('Unknown fixture pin');
      return identity;
    };
    const gate = new AgentGate(path);
    try { await test(gate, resolvePin); } finally { gate.close(); }
  } finally { rmSync(directory, { recursive: true, force: true }); }
}

async function siblingProposals(gate: AgentGate) {
  const parent = await issueGrant(broker, { ...root, scopes: [paid], calls: 2, budget: usd(700) });
  const childA = await delegateGrant(planner, parent, { holder: workerA.identity, scopes: [paid], calls: 1, budget: usd(400) });
  const childB = await delegateGrant(planner, parent, { holder: workerB.identity, scopes: [paid], calls: 2, budget: usd(600) });
  const proposalA = await present(workerA, [parent, childA], gate.challenge(op), op);
  const proposalB = await present(workerB, [parent, childB], gate.challenge(op), op);
  return { parent, childA, childB, proposalA, proposalB };
}

it('rejects an invocation from another leaf or another proof of the same operation', async () => {
  await withGate(async (gate, resolvePin) => {
    const { parent, childB, proposalA, proposalB } = await siblingProposals(gate);
    const anchor = gate.audit();
    const before = gate.preview(proposalB, op);
    expect(() => checkPreview(before, { ...proposalB, proof: proposalA.proof }, op, resolvePin)).toThrow('Inconsistent invocation');
    const anotherB = await present(workerB, [parent, childB], gate.challenge(op), op);
    expect(() => checkPreview(before, anotherB, op, resolvePin)).toThrow('Inconsistent preview proof');
    expect(gate.audit()).toEqual(anchor);
  });
}, 20000);

it('observes a sibling debit on the shared grant without consuming a previewed proof', async () => {
  await withGate(async (gate, resolvePin) => {
    const { parent, childA, childB, proposalA, proposalB } = await siblingProposals(gate);
    const ancestor = { grantRef: reference(parent), holder: planner.identity.did };
    const sibling = {
      grantRef: reference(childB), holder: workerB.identity.did, callsRemaining: 2, callsShortfall: 0,
      budget: { currency: 'USD', remainingMinor: 600, shortfallMinor: 0 },
    };
    const anchor = gate.audit();
    const before: Preview = gate.preview(proposalB, op);
    expect(before.proofRef).toBe(reference(proposalB.proof));
    const invocation = unpack('invocation', proposalB.proof).claims;
    expect(verifySignature('invocation', proposalB.proof, workerB.identity)).toBe(true);
    expect(before.observedAt).toBeGreaterThanOrEqual(invocation.iat);
    expect(before.observedAt).toBeLessThan(invocation.exp);
    expect(before.actor).toEqual({
      authority: broker.identity.did, principal: root.principal, mission: root.mission,
      agent: workerB.identity.did, keyId: keyId(workerB.identity), grantRefs: [reference(parent), reference(childB)],
      operation: describe(op).hash, proofExpiresAt: invocation.exp, approver: reviewer.identity.did,
    });
    expect(before.balances).toEqual([
      { ...ancestor, callsRemaining: 2, callsShortfall: 0, budget: { currency: 'USD', remainingMinor: 700, shortfallMinor: 0 } },
      sibling,
    ]);
    expect(() => gate.preview(proposalB, { ...op, body: Buffer.from([0, 255, 43]) })).toThrow('Preview unavailable.');
    gate.preview(proposalA, op);
    const approvedA = await approve(reviewer, proposalA, op);
    expect(() => gate.preview(approvedA, op)).toThrow('Preview requires a presentation without approval.');
    expect(gate.audit()).toEqual(anchor);
    const reserved = gate.authorize(approvedA, op);
    expect(reserved.allowed).toBe(true);
    expect(reserved.receipt?.event.refs).toEqual([reference(proposalA.proof), reference(parent), reference(childA)]);

    const after = gate.preview(proposalB, op);
    const shared = {
      ...ancestor, callsRemaining: 1, callsShortfall: 0, budget: { currency: 'USD', remainingMinor: 300, shortfallMinor: 100 },
    };
    expect(after.balances).toEqual([shared, sibling]);
    expect(() => checkPreview({ ...after, balances: after.balances.slice().reverse() }, proposalB, op, resolvePin))
      .toThrow('Inconsistent preview balance');
    const wrongShortfall = { ...after.balances[0], budget: { ...shared.budget, shortfallMinor: 0 } };
    expect(() => checkPreview({ ...after, balances: [wrongShortfall, after.balances[1]] }, proposalB, op, resolvePin))
      .toThrow('Inconsistent preview budget');
    const reused = await present(workerA, [parent, childA], gate.challenge(op), op);
    expect(gate.preview(reused, op).balances).toEqual([
      shared,
      { grantRef: reference(childA), holder: workerA.identity.did, callsRemaining: 0, callsShortfall: 1,
        budget: { currency: 'USD', remainingMinor: 0, shortfallMinor: 400 } },
    ]);
    expect(gate.history(anchor.count)).toEqual([reserved.receipt]);
  });
}, 20000);

it('omits a balance budget when the grant carries no budget', async () => {
  await withGate(async gate => {
    const unpriced: Operation = { ...op, ...free, charge: undefined };
    const grant = await issueGrant(broker, { ...root, scopes: [free], calls: 1 });
    const proposal = await present(planner, [grant], gate.challenge(unpriced), unpriced);
    const observed = gate.preview({ ...proposal, approval: undefined }, unpriced);
    expect(observed.actor.approver).toBeUndefined();
    expect(observed.balances).toEqual([
      { grantRef: reference(grant), holder: planner.identity.did, callsRemaining: 1, callsShortfall: 0 },
    ]);
  });
}, 20000);

it('shows a funded parent at zero when an unpriced child can still use the last call', async () => {
  await withGate(async gate => {
    const parent = await issueGrant(broker, { ...root, scopes: [paid, free], calls: 2, budget: usd(400) });
    const purchase = await delegateGrant(planner, parent, {
      holder: workerA.identity, scopes: [paid], calls: 1, budget: usd(400),
    });
    const lookup = await delegateGrant(planner, parent, { holder: workerB.identity, scopes: [free], calls: 1 });
    const priced = await present(workerA, [parent, purchase], gate.challenge(op), op);
    expect(gate.authorize(await approve(reviewer, priced, op), op).allowed).toBe(true);
    const read: Operation = { ...op, ...free, charge: undefined };
    const proposal = await present(workerB, [parent, lookup], gate.challenge(read), read);
    const { balances } = gate.preview(proposal, read);
    expect(balances[0].callsRemaining).toBe(1);
    expect(balances[0].budget).toEqual({ currency: 'USD', remainingMinor: 0, shortfallMinor: 0 });
    expect(balances[1]).not.toHaveProperty('budget');
    expect(gate.authorize(proposal, read).allowed).toBe(true);
  });
}, 20000);
