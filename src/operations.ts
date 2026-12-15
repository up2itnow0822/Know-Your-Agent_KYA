import { keyId, type Signer } from './keys.js';
import {
  current, digest, freshness, hash, lifetime, operation, presentation, randomId, seconds,
  type Operation, type Presentation,
} from './profile.js';
import { seal, unpack } from './wire.js';

/** Derive this operation from trusted routing, pricing and the bytes the tool actually consumes. */
export function describe(input: Operation) {
  const op = operation.parse(input);
  const description = { ...op, body: digest(op.body) };
  return { ...description, hash: digest(JSON.stringify(description)) };
}

export async function present(signer: Signer, chain: string[], nonce: string, input: Operation) {
  const grants = presentation.shape.chain.parse(chain);
  const leaf = grants.at(-1)!;
  const grant = unpack('grant', leaf).claims;
  const now = seconds();
  current(grant, lifetime, now);
  const op = describe(input);
  if (grant.sub !== signer.identity.did || grant.cnf.jkt !== keyId(signer.identity)) throw new Error('untrusted');
  if (grant.aud !== new URL(op.target).origin) throw new Error('wrong_context');
  const proof = await seal('invocation', signer, {
    iss: signer.identity.did, aud: grant.aud, tenant: grant.tenant, jti: randomId(),
    iat: now, exp: Math.min(grant.exp, now + freshness), grant: digest(leaf),
    operation: op.hash, nonce: hash.parse(nonce),
  });
  return { chain: grants, proof } as Presentation;
}

/** Sign after authenticating the reviewer and confirming the exact reviewed action. */
export async function approve(signer: Signer, request: Presentation, input: Operation) {
  const parsed = presentation.parse(request);
  const proof = unpack('invocation', parsed.proof).claims;
  const now = seconds();
  current(proof, freshness, now);
  if (proof.operation !== describe(input).hash) throw new Error('operation');
  const approval = await seal('approval', signer, {
    iss: signer.identity.did, aud: proof.aud, tenant: proof.tenant, jti: randomId(),
    iat: now, exp: proof.exp, operation: proof.operation, proof: digest(parsed.proof),
  });
  return { ...parsed, approval };
}
