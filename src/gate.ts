import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { isAbsolute, resolve } from 'node:path';
import { checkBatch, checkDecision, checkPreview, checkSignatures } from './confirmation.js';
import { z } from 'zod';
import { describe } from './operations.js';
import {
  amount, did, hash, id, identity, integer, operation, policy, presentation, role, time,
  type Identity, type Operation, type Policy, type Role,
} from './profile.js';

const actor = z.object({
  authority: did, principal: id, mission: id, agent: did, keyId: hash, grantRefs: z.array(hash).min(1).max(4),
  operation: hash, proofExpiresAt: time, approver: did.optional(),
}).strict();
const nonnegativeInteger = z.number().nonnegative().int().safe();
const previewBalance = z.object({
  grantRef: hash, holder: did, callsRemaining: nonnegativeInteger.max(1000000),
  callsShortfall: z.union([z.literal(0), z.literal(1)]),
  budget: z.object({
    currency: amount.shape.currency, remainingMinor: nonnegativeInteger, shortfallMinor: nonnegativeInteger,
  }).strict().optional(),
}).strict();
const preview = z.object({
  observedAt: time, proofRef: hash, actor, balances: z.array(previewBalance).min(1).max(4),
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
export type Preview = z.infer<typeof preview>;
export type PreviewBalance = z.infer<typeof previewBalance>;
export type Withdrawal = 'retire' | 'disable' | 'revoke' | 'cancel' | 'disablePrincipal';

class Unavailable extends Error {}
class InputLimit extends Error {}
class MissingExecutable extends Unavailable {}
const invalidResponse = 'Native gate returned an invalid response. Check the installed agent-id version and profile.';

function executable(binary = process.env.WEBMCP_AGENT_ID ?? resolve(__dirname, '../.lake/build/bin/agent-id')) {
  if (!isAbsolute(binary)) throw new Unavailable('Set WEBMCP_AGENT_ID to an absolute path to agent-id.');
  return binary;
}

/** The CLI displays only diagnostics produced by the adapter, never child process output or input. */
export function gateDiagnostic(error: unknown): string | undefined {
  if (error instanceof MissingExecutable && process.env.WEBMCP_AGENT_ID === undefined) {
    return 'Native gate is not configured. Set WEBMCP_AGENT_ID to the absolute path to agent-id.';
  }
  return error instanceof Unavailable ? error.message : undefined;
}

/** Never send proofs, operation bytes or other request data as process arguments. */
function invoke(binary: string, args: string[], request?: unknown): unknown {
  const input = request === undefined ? '' : JSON.stringify(request);
  if (Buffer.byteLength(input) > 2097152) throw new InputLimit('input limit');
  const result = spawnSync(binary, args, {
    input, encoding: 'utf8', shell: false, timeout: 10000, maxBuffer: 2097152,
  });
  const errorCode = result.error && 'code' in result.error ? result.error.code : undefined;
  if ((errorCode === 'ENOENT' || errorCode === 'ENOTDIR') && !existsSync(binary)) {
    throw new MissingExecutable('Native gate program was not found. Check the WEBMCP_AGENT_ID path.');
  }
  if (result.error || result.signal) {
    throw new Unavailable('Could not execute the native gate. Check permissions and runtime dependencies.');
  }
  return response(args[0], result.status, result.stdout);
}

function response(command: string, code: number | null, stdout: string): unknown {
  const denial = command === 'authorize' && code === 1;
  if (command === 'preview' && code === 2) {
    throw new Unavailable('Preview unavailable. Check the operation, challenge, current policy and ledger.');
  }
  if (code !== 0 && !denial) throw new Unavailable('Native gate command failed. Run agent-id doctor directly.');
  let output;
  try { output = JSON.parse(stdout); } catch { throw new Unavailable(invalidResponse); }
  if (command === 'authorize' && output?.allowed !== !denial) throw new Unavailable('Inconsistent decision');
  return output;
}

export function doctor(binary?: string) {
  const result = z.object({ status: z.literal('ready'), lean: z.string(), profile: z.literal('webmcp-id/2') })
    .safeParse(invoke(executable(binary), ['doctor']));
  if (!result.success) throw new Unavailable(invalidResponse);
  return result.data;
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

  // Cache only public keys. Every transaction in Lean rechecks eligibility and withdrawal.
  #resolvePin = (kid: string) => {
    const pin = this.#publicKeys.get(kid) ?? this.keyStatus(kid).pin.identity;
    this.#publicKeys.set(kid, pin);
    return pin;
  };

  /** Observe remaining balances for a proposal before approval or authorization. */
  preview(input: unknown, op: Operation): Preview {
    const request = presentation.parse(input);
    if (request.approval !== undefined) throw new Error('Preview requires a presentation without approval.');
    const output = this.#command('preview', { presentation: request, operation: encodeOperation(op) });
    try {
      const result = preview.parse(output);
      checkPreview(result, request, op, this.#resolvePin);
      return result;
    } catch {
      throw new Unavailable(invalidResponse);
    }
  }

  review(input: unknown, op: Operation): Actor {
    const inferred = describe(op).hash;
    const request = presentation.parse(input);
    checkSignatures(request, this.#resolvePin);
    const result = actor.parse(this.#command('review', { presentation: request, operation: encodeOperation(op) }));
    if (result.operation !== inferred) throw new Error('operation');
    return result;
  }

  authorize(input: unknown, op: Operation): Decision {
    const request = presentation.safeParse(input);
    const operationInput = operation.safeParse(op);
    if (!request.success || !operationInput.success) return { allowed: false, reason: 'invalid' };
    try {
      const body = { presentation: request.data, operation: encodeOperation(operationInput.data) };
      const result = decision.parse(this.#command('authorize', body));
      checkDecision(result, request.data, operationInput.data, this.#resolvePin);
      return result;
    } catch (error) {
      // The native transaction may have committed even if we cannot confirm its response.
      return { allowed: false, reason: error instanceof InputLimit ? 'invalid' : 'unavailable' };
    }
  }

  /** Each item commits separately. Do not execute any result if the response fails validation. */
  authorizeBatch(items: BatchItem[]): BatchResult[] {
    const parsed = z.array(item).min(1).max(64).parse(items);
    if (new Set(parsed.map(i => i.id)).size !== parsed.length) throw new Error('Duplicate batch ID');
    const body = parsed.map(i => ({ ...i, operation: encodeOperation(i.operation) }));
    try {
      const results = z.array(batchResult).length(body.length).parse(this.#command('batch', body));
      checkBatch(results, parsed, this.#resolvePin);
      return results;
    } catch (error) {
      if (error instanceof InputLimit) throw error;
      throw new Unavailable('Batch outcome uncertain. Reconcile reservations before retrying.');
    }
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
