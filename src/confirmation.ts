import { isDeepStrictEqual } from 'node:util';
import type { Actor, BatchItem, BatchResult, Decision } from './gate.js';
import { describe } from './operations.js';
import { digest, type Identity, type Operation, type Presentation } from './profile.js';
import { unpack, verifySignature, type Kind } from './wire.js';

type ResolvePin = (kid: string) => Identity;

/** Independent checks for the adapter. Only Lean decides policy and commits reservations. */
export function checkSignatures(request: Presentation, resolvePin: ResolvePin) {
  function checked<T extends Kind>(kind: T, raw: string) {
    const signed = unpack(kind, raw);
    if (!verifySignature(kind, raw, resolvePin(signed.kid))) throw new Error('Invalid signature');
    return signed;
  }
  const grants = request.chain.map(raw => checked('grant', raw));
  const proof = checked('invocation', request.proof);
  const approval = request.approval === undefined ? undefined : checked('approval', request.approval);
  return { grants, proof, approval };
}

function expectedActor(request: Presentation, op: Operation, resolvePin: ResolvePin): Actor {
  const { grants, proof, approval } = checkSignatures(request, resolvePin);
  const root = grants[0].claims;
  const refs = request.chain.map(digest);
  const expected: Actor = {
    authority: root.iss, principal: root.principal, mission: root.mission,
    keyId: proof.kid, agent: proof.claims.iss, proofExpiresAt: proof.claims.exp,
    operation: describe(op).hash, grantRefs: refs,
    ...(approval && { approver: approval.claims.iss }),
  };
  const proofRef = digest(request.proof);
  if (proof.claims.operation !== expected.operation || proof.claims.grant !== refs.at(-1)) {
    throw new Error('Inconsistent invocation');
  }
  if (approval && (approval.claims.proof !== proofRef || approval.claims.operation !== expected.operation)) {
    throw new Error('Inconsistent approval');
  }
  return expected;
}

function checkDenial(result: Extract<Decision, { allowed: false }>) {
  const event = result.receipt?.event;
  if (result.reason === 'unavailable' && !event) return;
  if (event?.kind !== 'deny' || event.reason !== result.reason || event.refs.length) {
    throw new Error('Inconsistent denial');
  }
}

// Two items may describe the same operation. Match the proof and grant chain as well.
export function checkDecision(result: Decision, request: Presentation, op: Operation, resolvePin: ResolvePin) {
  if (!result.allowed) return checkDenial(result);
  const event = result.receipt.event;
  const expected = expectedActor(request, op, resolvePin);
  if (!isDeepStrictEqual(result.actor, expected) || event.kind !== 'allow' || event.reason !== 'allow' ||
      !isDeepStrictEqual(event.refs, [digest(request.proof), ...expected.grantRefs])) {
    throw new Error('Inconsistent allow');
  }
}

/** Other writers may commit between items. Receipt sequences must still strictly increase. */
export function checkBatch(results: BatchResult[], items: BatchItem[], resolvePin: ResolvePin) {
  if (results.length !== items.length) throw new Error('Incomplete batch');
  const allowed = new Set<string>();
  let sequence = 0;
  for (const [index, { id, decision }] of results.entries()) {
    const item = items[index];
    if (id !== item.id) throw new Error('Inconsistent batch order');
    checkDecision(decision, item.presentation, item.operation, resolvePin);
    if (decision.allowed) {
      const proof = decision.receipt.event.refs[0];
      if (allowed.has(proof)) throw new Error('Repeated reservation');
      allowed.add(proof);
    }
    if (decision.receipt) {
      if (decision.receipt.event.seq <= sequence) throw new Error('Inconsistent receipt order');
      sequence = decision.receipt.event.seq;
    }
  }
}
