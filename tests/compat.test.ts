import { createHash, randomBytes } from 'node:crypto';
import * as childProcess from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { expect, it } from 'vitest';
import {
  AgentKey, AgentGate, issueGrant, delegateGrant, present, approve, didDocument, keyId,
  verifySignature, describe, type Authority, type BatchItem, type Decision, type Operation,
  type Policy, type Scope,
} from '../src/index.js';
import { unpack } from '../src/wire.js';
import { checkBatch, checkDecision } from '../src/confirmation.js';

const tenant = 'test', audience = 'https://invoices.example';
const scope: Scope = { action: 'reserve', resource: 'invoice:42', method: 'POST' };
const usd = (minor: number) => ({ currency: 'USD', minor });
const op: Operation = {
  ...scope, target: audience + '/42?revision=1', contentType: 'application/json',
  body: Buffer.from('{"invoice":42}'), charge: usd(400),
};
const broker = AgentKey.generate('did:web:broker.example');
const planner = AgentKey.generate('did:web:planner.example');
const worker = AgentKey.generate('did:web:worker.example');
const reviewer = AgentKey.generate('did:web:reviewer.example');
const policy: Policy = {
  tenant, audience, authority: broker.identity.did, version: 'first',
  rules: [{ ...scope, maxCharge: usd(500), approver: reviewer.identity.did }],
};
const terms: Authority = { holder: worker.identity, scopes: [scope], calls: 2, budget: usd(500) };
const root = {
  ...terms, tenant, audience, principal: 'account-7', mission: 'job-42',
  holder: planner.identity, depth: 1, ttl: 120,
};
const nonce = () => randomBytes(32).toString('base64url');
async function chain() {
  const parent = await issueGrant(broker, root);
  return [parent, await delegateGrant(planner, parent, terms)];
}

it('binds the DID document to its RFC 7638 key identifier', () => {
  const { x, did } = worker.identity;
  const encoded = JSON.stringify({ crv: 'Ed25519', kty: 'OKP', x });
  const kid = createHash('sha256').update(encoded).digest('base64url');
  expect(keyId(worker.identity)).toBe(kid);
  expect(didDocument(worker.identity).authentication).toEqual([did + '#' + kid]);
});
it('restores the original public identity from an encrypted PKCS#8 backup', () => {
  const passphrase = nonce();
  const pem = worker.backup(passphrase);
  expect(pem).toMatch(/^-----BEGIN ENCRYPTED PRIVATE KEY-----/);
  expect(AgentKey.restore(worker.identity.did, pem, passphrase).identity).toEqual(worker.identity);
});
it('requires a suitable backup passphrase', () => {
  expect(() => worker.backup('')).toThrow();
});
it('generates the published operation hash for the exact invoice bytes', () => {
  expect(describe(op).hash).toBe('azAkN2dzq_eLytwqTAFGt8R8clFbfW9GLXcr_-M8G_A');
});
it('normalizes property order for scope and price', () => {
  const reversed = { ...op, charge: { minor: 400, currency: 'USD' } };
  expect(describe(reversed).hash).toBe(describe(op).hash);
});
it('includes the original byte sequence in the operation digest', () => {
  const binary = { ...op, body: Buffer.from([0, 255, 0]) };
  expect(describe(binary).body).toEqual(createHash('sha256').update(binary.body).digest('base64url'));
});
it('enforces the one MiB body boundary', () => {
  expect(() => describe({ ...op, body: Buffer.alloc(1048576) })).not.toThrow();
  expect(() => describe({ ...op, body: Buffer.alloc(1048577) })).toThrow();
});
it('requires HTTPS for operation binding', () => {
  expect(() => describe({ ...op, target: 'http://invoices.example/' })).toThrow();
});
it('issues typed, independently checkable signatures from a signer callback', async () => {
  const external = { identity: broker.identity, signMessage: async (data: Uint8Array) => broker.signMessage(data) };
  const grant = await issueGrant(external, root);
  expect(verifySignature('grant', grant, broker.identity)).toBe(true);
  expect(verifySignature('invocation', grant, broker.identity)).toBe(false);
  expect(verifySignature('grant', grant, worker.identity)).toBe(false);
});
it('checks that a signing callback corresponds to its declared key', async () => {
  const other = { identity: broker.identity, signMessage: (data: Uint8Array) => planner.signMessage(data) };
  await expect(issueGrant(other, root)).rejects.toThrow('signature rejected');
});
it('limits the lifetime of a new root to 900 seconds', async () => {
  await expect(issueGrant(broker, { ...root, ttl: 901 })).rejects.toThrow();
});
it('preserves the delegated principal, mission and tenant', async () => {
  const [, child] = await chain();
  expect(unpack('grant', child).claims).toMatchObject({
    principal: root.principal, mission: root.mission, tenant, aud: audience, depth: 0,
  });
});

const expansions: [string, Partial<Authority>][] = [
  ['call limit', { calls: 3 }], ['depth', { depth: 1 }], ['expiry', { ttl: 200 }],
  ['amount', { budget: usd(600) }], ['currency', { budget: { currency: 'EUR', minor: 400 } }],
  ['scope', { scopes: [{ ...scope, resource: 'invoice:7' }] }],
];
it.each(expansions)('requires narrowing of the %s at a handoff', async (_, change) => {
  const parent = await issueGrant(broker, root);
  await expect(delegateGrant(planner, parent, { ...terms, ...change })).rejects.toThrow('delegation');
});
it('limits presentation to the leaf holder', async () => {
  await expect(present(planner, await chain(), nonce(), op)).rejects.toThrow('untrusted');
});
it('binds the audience to the operation origin', async () => {
  await expect(present(worker, await chain(), nonce(), { ...op, target: 'https://other.example/' }))
    .rejects.toThrow('wrong_context');
});
it('binds an independent review signature to the actual price', async () => {
  const proposal = await present(worker, await chain(), nonce(), op);
  await expect(approve(reviewer, proposal, { ...op, charge: usd(401) })).rejects.toThrow('operation');
});

async function usingGate(action: (gate: AgentGate, path: string, links: string[]) => Promise<void>) {
  const dir = mkdtempSync(join(tmpdir(), 'agent-compat-'));
  const path = join(dir, 'gate.sqlite');
  try {
    const gate = new AgentGate(path, policy);
    try {
      const expiry = Math.floor(Date.now() / 1000) + 600;
      gate.enroll(broker.identity, 'authority', expiry);
      gate.enroll(worker.identity, 'agent', expiry);
      gate.enroll(planner.identity, 'agent', expiry);
      gate.enroll(reviewer.identity, 'approver', expiry);
      await action(gate, path, await chain());
    } finally {
      gate.close();
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
const propose = (gate: AgentGate, links: string[]) => present(worker, links, gate.challenge(op), op);
const signed = async (gate: AgentGate, links: string[]) => approve(reviewer, await propose(gate, links), op);

it('requires review, accepts the approved request once and verifies the checkpoint', async () => {
  await usingGate(async (gate, _, links) => {
    const req = await propose(gate, links);
    expect(gate.authorize(req, op).reason).toBe('approval');
    expect(gate.review(req, op).principal).toBe(root.principal);
    const approved = await approve(reviewer, req, op);
    const result = gate.authorize(approved, op);
    expect(result.allowed).toBe(true);
    expect(gate.audit(result.receipt!.hash).count).toBe(7);
    expect(gate.authorize(approved, op).reason).toBe('challenge');
    expect(gate.history(5).map(r => r.event.reason)).toEqual(['approval', 'allow', 'challenge']);
  });
}, 20000);
it('reopens the native ledger without resetting the allowance', async () => {
  await usingGate(async (gate, path, links) => {
    expect(gate.authorize(await signed(gate, links), op).allowed).toBe(true);
    gate.close();
    const reopened = new AgentGate(path);
    try {
      expect(reopened.authorize(await signed(reopened, links), op).reason).toBe('exhausted');
    } finally { reopened.close(); }
  });
}, 20000);
it('withdraws queued work despite an earlier approval', async () => {
  await usingGate(async (gate, _, links) => {
    const req = await signed(gate, links);
    gate.withdraw('cancel', root.mission);
    expect(gate.authorize(req, op).reason).toBe('withdrawn');
  });
}, 20000);
it('honors key retirement even when public material is cached', async () => {
  await usingGate(async (gate, _, links) => {
    const req = await signed(gate, links);
    const kid = keyId(worker.identity);
    gate.withdraw('retire', kid);
    expect(gate.keyStatus(kid).active).toBe(false);
    expect(gate.authorize(req, op).reason).toBe('withdrawn');
  });
}, 20000);
it('resets outstanding challenges on policy change', async () => {
  await usingGate(async (gate, _, links) => {
    const req = await signed(gate, links);
    gate.updatePolicy({ ...policy, version: 'second' });
    expect(gate.authorize(req, op).reason).toBe('challenge');
  });
}, 20000);
it('binds the server-selected query before spending', async () => {
  await usingGate(async (gate, _, links) => {
    const req = await signed(gate, links);
    expect(gate.authorize(req, { ...op, target: audience + '/42' }).reason).toBe('operation');
    expect(gate.authorize(req, op).allowed).toBe(true);
  });
}, 20000);
it('refuses authorization after close', async () => {
  await usingGate(async (gate, _, links) => {
    const req = await signed(gate, links);
    gate.close();
    expect(gate.authorize(req, op)).toEqual({ allowed: false, reason: 'unavailable' });
  });
}, 20000);
it('refuses relative ledger or binary paths', () => {
  expect(() => new AgentGate('relative.sqlite')).toThrow();
  expect(() => new AgentGate('/tmp/demo.sqlite', undefined, { binary: 'agent-id' })).toThrow();
});
it('returns ordered native decisions while using one shared ledger per batch', async () => {
  await usingGate(async (gate, _, links) => {
    const first = { id: 'one', presentation: await signed(gate, links), operation: op };
    const second = { id: 'two', presentation: await signed(gate, links), operation: op };
    expect(() => gate.authorizeBatch([first, first])).toThrow();
    const results = gate.authorizeBatch([first, second]);
    expect(results.map(r => [r.id, r.decision.reason])).toEqual([['one', 'allow'], ['two', 'exhausted']]);
  });
}, 20000);
it('verifies a prior audit prefix after a new decision', async () => {
  await usingGate(async (gate, _, links) => {
    const anchor = gate.audit();
    expect(gate.authorize(await signed(gate, links), op).allowed).toBe(true);
    expect(gate.auditFrom(anchor).count).toBe(anchor.count + 1);
    expect(() => gate.auditFrom({ ...anchor, checkpoint: nonce() })).toThrow();
  });
}, 20000);

const reference = (raw: string) => createHash('sha256').update(raw).digest('base64url');
async function freshItem(gate: AgentGate, id: string, holder = worker, operation = op): Promise<BatchItem> {
  const grant = await issueGrant(broker, { ...root, holder: holder.identity, depth: 0 });
  const proposal = await present(holder, [grant], gate.challenge(operation), operation);
  const presentation = await approve(reviewer, proposal, operation);
  expect(verifySignature('grant', grant, broker.identity)).toBe(true);
  expect(verifySignature('invocation', presentation.proof, holder.identity)).toBe(true);
  expect(verifySignature('approval', presentation.approval!, reviewer.identity)).toBe(true);
  return { id, presentation, operation };
}

async function usingReopenedGate(action: (gate: AgentGate, path: string) => Promise<void>) {
  await usingGate(async (initial, path) => {
    initial.close();
    const reopened = new AgentGate(path);
    try { await action(reopened, path); } finally { reopened.close(); }
  });
}

// Each comparison reuses the same public keys. Read each pin once from this test's ledger.
function signingPins(gate: AgentGate) {
  const pins = new Map([broker, worker, reviewer].map(key => {
    const kid = keyId(key.identity);
    return [kid, gate.keyStatus(kid).pin.identity] as const;
  }));
  return (kid: string) => {
    const pin = pins.get(kid);
    if (!pin) throw new Error('Unexpected signer');
    return pin;
  };
}

function expectAllowRefs(result: Decision, item: BatchItem) {
  expect(result.allowed).toBe(true);
  if (!result.allowed) throw new Error('Expected native allow');
  const grants = item.presentation.chain.map(reference);
  expect(result.actor.grantRefs).toEqual(grants);
  expect(result.actor.operation).toBe(describe(item.operation).hash);
  expect(result.receipt.event.refs).toEqual([reference(item.presentation.proof), ...grants]);
}

function expectReconciliation(action: () => unknown, items: BatchItem[]) {
  let failure: unknown;
  try { action(); } catch (error) { failure = error; }
  expect(failure).toBeInstanceOf(Error);
  if (!(failure instanceof Error)) throw new Error('Expected reconciliation error');
  expect(failure.message).toMatch(/reconcile/i);
  for (const { presentation, operation } of items) {
    for (const raw of [...presentation.chain, presentation.proof, presentation.approval!]) {
      expect(failure.message).not.toContain(raw);
    }
    expect(failure.message).not.toContain(Buffer.from(operation.body).toString('utf8'));
  }
}

it('preserves a native untrusted denial for a valid signed unenrolled holder', async () => {
  await usingReopenedGate(async (gate, path) => {
    const outsider = AgentKey.generate('did:web:unenrolled.example');
    const item = await freshItem(gate, 'unenrolled', outsider);
    const binary = process.env.WEBMCP_AGENT_ID ?? join(__dirname, '../.lake/build/bin/agent-id');
    const native = childProcess.spawnSync(binary, ['authorize', path], {
      input: JSON.stringify({ presentation: item.presentation,
        operation: { ...op, body: Buffer.from(op.body).toString('base64url') } }),
      encoding: 'utf8', shell: false, timeout: 10000,
    });
    expect(native.error).toBeUndefined();
    expect(native.status).toBe(1);
    expect(JSON.parse(native.stdout)).toMatchObject({ allowed: false, reason: 'untrusted' });
    const anchor = gate.audit();
    const result = gate.authorize(item.presentation, item.operation);
    expect(result).toMatchObject({ allowed: false, reason: 'untrusted' });
    expect(result.receipt).toBeDefined();
    expect(gate.history(anchor.count)).toEqual([result.receipt]);
  });
}, 20000);

it('commits ordered allow, untrusted, allow decisions with exact receipts after reopening', async () => {
  await usingReopenedGate(async gate => {
    const outsider = AgentKey.generate('did:web:unenrolled.example');
    const items = [await freshItem(gate, 'first'), await freshItem(gate, 'outsider', outsider),
      await freshItem(gate, 'last')];
    expect(new Set(items.map(i => i.presentation.proof)).size).toBe(3);
    expect(new Set(items.map(i => i.presentation.chain[0])).size).toBe(3);
    const anchor = gate.audit();
    const results = gate.authorizeBatch(items);
    expect(results.map(r => [r.id, r.decision.reason])).toEqual([
      ['first', 'allow'], ['outsider', 'untrusted'], ['last', 'allow'],
    ]);
    expectAllowRefs(results[0].decision, items[0]);
    expectAllowRefs(results[2].decision, items[2]);
    expect(results.every(r => r.decision.receipt !== undefined)).toBe(true);
    expect(gate.history(anchor.count)).toEqual(results.map(r => r.decision.receipt));
    expect(gate.authorize(items[0].presentation, op).reason).toBe('challenge');
    expect(gate.authorize(items[2].presentation, op).reason).toBe('challenge');
  });
}, 20000);

const invalidEnvelopes: [string, (item: BatchItem) => unknown][] = [
  ['duplicate IDs', item => [item, item]],
  ['an unsupported operation', item => [item, { ...item, id: 'bad', operation: { ...op, method: 'TRACE' } }]],
  ['a missing required field', item => [item, { id: 'missing', presentation: item.presentation }]],
  ['more than 64 entries', item => Array.from({ length: 65 }, (_, i) => ({ ...item, id: 'item-' + i }))],
];
it.each(invalidEnvelopes)('rejects %s before committing any batch entry', async (_, invalid) => {
  await usingReopenedGate(async gate => {
    const item = await freshItem(gate, 'valid');
    const anchor = gate.audit();
    // Deliberately bypass the static API only to exercise runtime envelope validation.
    expect(() => gate.authorizeBatch(invalid(item) as BatchItem[])).toThrow();
    expect(gate.audit()).toEqual(anchor);
    expect(gate.history(anchor.count)).toEqual([]);
    expectAllowRefs(gate.authorize(item.presentation, op), item);
  });
}, 20000);

it('rejects an aggregate input over two MiB without committing any entry', async () => {
  await usingReopenedGate(async gate => {
    const largeOperation = { ...op, body: Buffer.alloc(800_000, 42) };
    const items = [await freshItem(gate, 'first', worker, largeOperation),
      await freshItem(gate, 'second', worker, largeOperation),
      await freshItem(gate, 'third', worker, largeOperation)];
    const encoded = items.map(i => ({ ...i,
      operation: { ...i.operation, body: Buffer.from(i.operation.body).toString('base64url') } }));
    expect(Buffer.byteLength(JSON.stringify(encoded))).toBeGreaterThan(2_097_152);
    const anchor = gate.audit();
    expect(() => gate.authorizeBatch(items)).toThrow();
    expect(gate.audit()).toEqual(anchor);
    expect(gate.history(anchor.count)).toEqual([]);
    for (const item of items) expectAllowRefs(gate.authorize(item.presentation, item.operation), item);
  });
}, 20000);

it('lets native reject an opaque invalid token while another batch item commits', async () => {
  await usingReopenedGate(async gate => {
    const invalid = await freshItem(gate, 'invalid');
    invalid.presentation.proof = 'invalid.compact.token';
    const valid = await freshItem(gate, 'valid');
    const anchor = gate.audit();
    const results = gate.authorizeBatch([invalid, valid]);
    expect(results.map(r => [r.id, r.decision.reason])).toEqual([['invalid', 'invalid'], ['valid', 'allow']]);
    expectAllowRefs(results[1].decision, valid);
    expect(gate.history(anchor.count)).toEqual(results.map(r => r.decision.receipt));
  });
}, 20000);

it('confirms real native allows and rejects a receipt from another proof for the same grant and operation', async () => {
  await usingReopenedGate(async gate => {
    const grant = await issueGrant(broker, { ...root, holder: worker.identity, depth: 0, budget: usd(800) });
    const first: BatchItem = { id: 'first', presentation: await signed(gate, [grant]), operation: op };
    const second: BatchItem = { id: 'second', presentation: await signed(gate, [grant]), operation: op };
    expect(first.presentation.proof).not.toBe(second.presentation.proof);
    const anchor = gate.audit();
    const firstDecision = gate.authorize(first.presentation, op);
    const secondDecision = gate.authorize(second.presentation, op);
    expectAllowRefs(firstDecision, first);
    expectAllowRefs(secondDecision, second);
    if (!firstDecision.allowed || !secondDecision.allowed) throw new Error('Expected two native allows');
    const pins = signingPins(gate);
    expect(() => checkDecision(firstDecision, first.presentation, op, pins)).not.toThrow();
    expect(() => checkDecision(secondDecision, second.presentation, op, pins)).not.toThrow();
    const ordered = [{ id: first.id, decision: firstDecision }, { id: second.id, decision: secondDecision }];
    expect(() => checkBatch(ordered, [first, second], pins)).not.toThrow();
    // Each decision still matches its item. Only the receipt sequence is wrong.
    expect(() => checkBatch(ordered.slice().reverse(), [second, first], pins)).toThrow('receipt order');
    const substituted = { ...secondDecision, receipt: firstDecision.receipt };
    expect(() => checkDecision(substituted, second.presentation, op, pins)).toThrow();
    expect(() => checkBatch([{ id: second.id, decision: substituted }], [second], pins)).toThrow();
    expect(gate.history(anchor.count)).toEqual([firstDecision.receipt, secondDecision.receipt]);
  });
}, 20000);

it('refuses confirmation of a real native allow when the independent ledger has no enrolled pins', async () => {
  await usingReopenedGate(async (gate, path) => {
    const item = await freshItem(gate, 'valid');
    const decision = gate.authorize(item.presentation, op);
    expectAllowRefs(decision, item);
    const withoutPins = new AgentGate(join(dirname(path), 'without-pins.sqlite'), policy);
    try {
      const pins = (kid: string) => withoutPins.keyStatus(kid).pin.identity;
      expect(() => checkDecision(decision, item.presentation, op, pins)).toThrow();
      expect(() => checkBatch([{ id: item.id, decision }], [item], pins)).toThrow();
    } finally { withoutPins.close(); }
  });
}, 20000);

it('confirms a real repeated-proof denial and rejects a duplicated allow under another ID', async () => {
  await usingReopenedGate(async gate => {
    const first = await freshItem(gate, 'first');
    const second = { ...first, id: 'second' };
    const anchor = gate.audit();
    const results = gate.authorizeBatch([first, second]);
    expect(results.map(r => r.decision.reason)).toEqual(['allow', 'challenge']);
    const pins = signingPins(gate);
    expect(() => checkBatch(results, [first, second], pins)).not.toThrow();
    const duplicated = [results[0], { id: second.id, decision: results[0].decision }];
    expect(() => checkBatch(duplicated, [first, second], pins)).toThrow();
    expect(gate.history(anchor.count)).toEqual(results.map(r => r.decision.receipt));
  });
}, 20000);

it('reports a sanitized reconciliation error when a closed gate cannot authorize a batch', async () => {
  await usingReopenedGate(async gate => {
    const items = [await freshItem(gate, 'valid')];
    gate.close();
    expectReconciliation(() => gate.authorizeBatch(items), items);
  });
}, 20000);
