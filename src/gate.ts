import { spawnSync } from 'node:child_process';
import { isAbsolute, resolve } from 'node:path';
import { z } from 'zod';
import { describe } from './operations.js';
import {
  did, hash, id, identity, integer, operation, policy, presentation, role, time,
  type Identity, type Operation, type Policy, type Role,
} from './profile.js';
import { unpack, verifySignature, type Kind } from './wire.js';

const actor = z.object({
  authority: did, principal: id, mission: id, agent: did, keyId: hash, grantRefs: z.array(hash).min(1).max(4),
  operation: hash, proofExpiresAt: time, approver: did.optional(),
}).strict();
const receipt = z.object({
  event: z.object({
    id: hash, seq: integer, atTime: time, policy: hash, kind: id, reason: id, refs: z.array(hash), previous: hash,
  }).strict(), hash,
}).strict();
const decision = z.discriminatedUnion('allowed', [
  z.object({ allowed: z.literal(true), reason: z.literal('allow'), actor, receipt }).strict(),
  z.object({
    allowed: z.literal(false), reason: z.enum(['invalid', 'expired', 'untrusted', 'withdrawn', 'wrong_context',
      'delegation', 'policy', 'operation', 'approval', 'challenge', 'exhausted', 'unavailable']),
    receipt: receipt.optional(),
  }).strict(),
]);
const status = z.object({
  pin: z.object({ identity, role, expiresAt: time }), active: z.boolean(), disabled: z.boolean(), retired: z.boolean(),
});
const ok = z.object({ status: z.literal('ok') });
const checkpoint = z.object({ count: integer, checkpoint: hash }).strict();
const item = z.object({ id, presentation, operation }).strict();
const batchResult = z.object({ id, decision }).strict();
export type Checkpoint = z.infer<typeof checkpoint>;
export type BatchItem = z.infer<typeof item>;
export type BatchResult = z.infer<typeof batchResult>;
export type Decision = z.infer<typeof decision>;
export type Receipt = z.infer<typeof receipt>;
export type Actor = z.infer<typeof actor>;
export type Withdrawal = 'retire' | 'disable' | 'revoke' | 'cancel' | 'disablePrincipal';

class Unavailable extends Error {}
function executable(binary = process.env.WEBMCP_AGENT_ID ?? resolve(__dirname, '../.lake/build/bin/agent-id')) {
  if (!isAbsolute(binary)) throw new Unavailable('Expected an absolute path to agent-id');
  return binary;
}

/** Never send proofs, operation bytes or other request data as process arguments. */
function invoke(binary: string, args: string[], request?: unknown): unknown {
  const input = request === undefined ? '' : JSON.stringify(request);
  if (Buffer.byteLength(input) > 2097152) throw new Error('input limit');
  const result = spawnSync(binary, args, {
    input, encoding: 'utf8', shell: false, timeout: 10000, maxBuffer: 2097152,
  });
  if (result.error || result.signal) throw new Unavailable('Native gate unavailable');
  return response(args[0], result.status, result.stdout);
}

function response(command: string, code: number | null, stdout: string): unknown {
  const denial = command === 'authorize' && code === 1;
  if (code !== 0 && !denial) throw new Unavailable('Native command refused');
  let output;
  try { output = JSON.parse(stdout); } catch { throw new Unavailable('Invalid native response'); }
  if (command === 'authorize' && output?.allowed !== !denial) throw new Unavailable('Inconsistent decision');
  return output;
}

export function doctor(binary?: string) {
  return z.object({ status: z.literal('ready'), lean: z.string(), profile: z.literal('webmcp-id/2') })
    .parse(invoke(executable(binary), ['doctor']));
}

function encodeOperation(input: Operation) {
  const op = operation.parse(input);
  return { ...op, body: Buffer.from(op.body).toString('base64url') };
}

/** A synchronous adapter. The native executable owns policy checks, state, atomic debits and receipts. */
export class AgentGate {
  readonly #path: string;
  readonly #binary: string;
  readonly #publicKeys = new Map<string, Identity>();
  #closed = false;

  /** Supplying a policy exclusively initializes a new ledger. Omit it to use an existing native ledger. */
  constructor(path: string, initial?: Policy, options: { binary?: string } = {}) {
    if (!isAbsolute(path)) throw new Error('Expected an absolute path to a private ledger');
    this.#path = path;
    this.#binary = executable(options.binary);
    if (initial !== undefined) ok.parse(this.#command('init', policy.parse(initial)));
  }

  #command(command: string, body?: unknown, extra: string[] = []) {
    if (this.#closed) throw new Unavailable('Gate closed');
    return invoke(this.#binary, [command, this.#path, ...extra], body);
  }

  enroll(input: Identity, purpose: Role, expiresAt: number) {
    const pin = identity.parse(input);
    const kid = hash.parse(this.#command('enroll', {
      identity: pin, role: role.parse(purpose), expiresAt: time.parse(expiresAt),
    }));
    this.#publicKeys.set(kid, pin);
    return kid;
  }

  keyStatus(kid: string) { return status.parse(this.#command('status', { kid: hash.parse(kid) })); }
  updatePolicy(next: Policy) { ok.parse(this.#command('policy', policy.parse(next))); }
  withdraw(kind: Withdrawal, value: string) { ok.parse(this.#command('withdraw', { kind, value })); }
  challenge(input: Operation) { return hash.parse(this.#command('challenge', encodeOperation(input))); }

  #checkSignature(kind: Kind, raw: string) {
    const { kid } = unpack(kind, raw);
    // Cache only public key material. Lean rechecks eligibility and withdrawal in every transaction.
    const pin = this.#publicKeys.get(kid) ?? this.keyStatus(kid).pin.identity;
    if (!verifySignature(kind, raw, pin)) throw new Error('invalid signature');
  }

  #request(input: unknown, op: Operation) {
    const request = presentation.parse(input);
    for (const grant of request.chain) this.#checkSignature('grant', grant);
    this.#checkSignature('invocation', request.proof);
    if (request.approval !== undefined) this.#checkSignature('approval', request.approval);
    return { presentation: request, operation: encodeOperation(op) };
  }

  review(input: unknown, op: Operation): Actor {
    const inferred = describe(op).hash;
    const result = actor.parse(this.#command('review', this.#request(input, op)));
    if (result.operation !== inferred) throw new Error('operation');
    return result;
  }

  authorize(input: unknown, op: Operation): Decision {
    try {
      const inferred = describe(op).hash;
      const result = decision.parse(this.#command('authorize', this.#request(input, op)));
      if (result.allowed && result.actor.operation !== inferred) return { allowed: false, reason: 'operation' };
      return result;
    } catch (error) {
      return { allowed: false, reason: error instanceof Unavailable ? 'unavailable' : 'invalid' };
    }
  }

  /** Each item commits separately. Do not execute any result if the response fails validation. */
  authorizeBatch(items: BatchItem[]): BatchResult[] {
    const parsed = z.array(item).min(1).max(64).parse(items);
    if (new Set(parsed.map(i => i.id)).size !== parsed.length) throw new Error('Duplicate batch ID');
    const body = parsed.map(i => ({ id: i.id, ...this.#request(i.presentation, i.operation) }));
    const results = z.array(batchResult).length(body.length).parse(this.#command('batch', body));
    results.forEach(({ id, decision }, i) => {
      if (id !== parsed[i].id ||
          (decision.allowed && decision.actor.operation !== describe(parsed[i].operation).hash)) {
        throw new Unavailable('Inconsistent batch decision');
      }
    });
    return results;
  }

  history(after = 0, limit = 1000): Receipt[] {
    return z.array(receipt).parse(this.#command('history', {
      after: z.number().nonnegative().int().safe().parse(after), limit: integer.max(1000).parse(limit),
    }));
  }

  audit(expected?: string) {
    const extra = expected === undefined ? [] : [hash.parse(expected)];
    return checkpoint.parse(this.#command('audit', undefined, extra));
  }

  auditFrom(anchor: Checkpoint) {
    return checkpoint.parse(this.#command('audit-from', checkpoint.parse(anchor)));
  }

  close() { this.#closed = true; this.#publicKeys.clear(); }
  [Symbol.dispose]() { this.close(); }
}
