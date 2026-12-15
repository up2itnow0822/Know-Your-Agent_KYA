import { strict as assert } from 'node:assert';
import { once } from 'node:events';
import { mkdtempSync, rmSync } from 'node:fs';
import { createServer, type IncomingMessage } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { AgentGate, AgentKey, delegateGrant, issueGrant, present, type Operation } from './index.js';

async function readSmallBody(request: IncomingMessage) {
  const parts: Buffer[] = [];
  let size = 0;
  for await (const part of request) {
    size += part.length;
    if (size > 1024) throw new Error('demo body limit');
    parts.push(part);
  }
  return Buffer.concat(parts);
}

/** Disposable local demo. Production traffic requires authenticated transport and protected signers. */
async function exercise(gate: AgentGate, issuer: AgentKey, tenant: string, audience: string, op: Operation) {
  const planner = AgentKey.generate('did:web:planner.example');
  const worker = AgentKey.generate('did:web:worker.example');
  const expiry = Math.floor(Date.now() / 1000) + 300;
  gate.enroll(issuer.identity, 'authority', expiry);
  gate.enroll(planner.identity, 'agent', expiry);
  gate.enroll(worker.identity, 'agent', expiry);

  const { action, resource, method } = op;
  const scopes = [{ action, resource, method }];
  const mission = 'lookup-42';
  const root = await issueGrant(issuer, {
    tenant, audience, mission, principal: 'account-7', scopes,
    holder: planner.identity, calls: 2, depth: 1, ttl: 120,
  });
  const leaf = await delegateGrant(planner, root, { holder: worker.identity, scopes, calls: 2 });
  const decisions: string[] = [];
  const path = '/invoice/42?revision=1';
  const server = createServer(async (req, res) => {
    try {
      const proof = req.headers['x-demo-presentation'];
      if (req.method !== 'POST' || req.url !== path || req.headers['content-type'] !== 'application/json' ||
          typeof proof !== 'string') throw new Error('unexpected route');
      const presented: unknown = JSON.parse(Buffer.from(proof, 'base64url').toString('utf8'));
      const result = gate.authorize(presented, {
        action: 'invoice.lookup', resource: 'invoice:42', method: req.method,
        target: audience + req.url, contentType: 'application/json', body: await readSmallBody(req),
      });
      decisions.push(result.reason);
      res.writeHead(result.allowed ? 200 : 403).end();
    } catch {
      res.writeHead(400).end();
    }
  });
  server.listen(0, '127.0.0.1');
  try {
    await once(server, 'listening');
    const address = server.address();
    if (!address || typeof address === 'string') throw new Error('demo listener');
    const prepare = () => present(worker, [root, leaf], gate.challenge(op), op);
    const submit = async (request: Awaited<ReturnType<typeof prepare>>) => {
      const response = await fetch('http://127.0.0.1:' + address.port + path, {
        method: op.method, body: Buffer.from(op.body),
        headers: { 'content-type': op.contentType,
          'x-demo-presentation': Buffer.from(JSON.stringify(request)).toString('base64url') },
        redirect: 'error', signal: AbortSignal.timeout(10000),
      });
      await response.arrayBuffer();
      return response.status;
    };
    const first = await prepare();
    const http = [await submit(first), await submit(first)];
    const queued = await prepare();
    gate.withdraw('cancel', mission);
    http.push(await submit(queued));
    assert.deepEqual(http, [200, 403, 403]);
    assert.deepEqual(decisions, ['allow', 'challenge', 'withdrawn']);
    gate.audit();
    return { http, decisions, audit: 'verified' };
  } finally {
    server.close();
    server.closeAllConnections();
  }
}

export async function demo() {
  const dir = mkdtempSync(join(tmpdir(), 'webmcp-demo-'));
  try {
    const tenant = 'demo', audience = 'https://tool.example';
    const issuer = AgentKey.generate('did:web:broker.example');
    const scope = { action: 'invoice.lookup', resource: 'invoice:42', method: 'POST' as const };
    const op = {
      ...scope, target: audience + '/invoice/42?revision=1',
      contentType: 'application/json' as const, body: Buffer.from('{"invoice":42}'),
    };
    const gate = new AgentGate(join(dir, 'demo.sqlite'), {
      tenant, audience, authority: issuer.identity.did, version: 'initial', rules: [scope],
    });
    try {
      return await exercise(gate, issuer, tenant, audience, op);
    } finally {
      gate.close();
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}
