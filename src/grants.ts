import {
  current, digest, lifetime, randomId, root, seconds, terms,
  type Authority, type Grant, type GrantRequest,
} from './profile.js';
import { keyId, type Signer } from './keys.js';
import { seal, unpack } from './wire.js';

function common(signer: Signer, request: Authority, now: number, expires: number) {
  return {
    iss: signer.identity.did, sub: request.holder.did, cnf: { jkt: keyId(request.holder) },
    iat: now, exp: expires, jti: randomId(), scopes: request.scopes, calls: request.calls,
    budget: request.budget, depth: request.depth ?? 0,
  };
}

/** Only the trusted broker should call this after validating consent. */
export async function issueGrant(signer: Signer, input: GrantRequest) {
  const request = root.parse(input);
  const now = seconds();
  return seal('grant', signer, {
    ...common(signer, request, now, now + (request.ttl ?? lifetime)),
    aud: request.audience, tenant: request.tenant, principal: request.principal, mission: request.mission,
  });
}

function withinLimits(child: Grant, parent: Grant) {
  const subset = child.scopes.every(s => parent.scopes.some(p =>
    s.action === p.action && s.resource === p.resource && s.method === p.method));
  if (!subset || child.depth >= parent.depth || child.calls > parent.calls || child.exp > parent.exp) return false;
  return !child.budget || (parent.budget && child.budget.currency === parent.budget.currency &&
    child.budget.minor <= parent.budget.minor);
}

export async function delegateGrant(signer: Signer, parentToken: string, input: Authority) {
  const request = terms.parse(input);
  const parent = unpack('grant', parentToken).claims;
  const now = seconds();
  current(parent, lifetime, now);
  const child = {
    ...common(signer, request, now, request.ttl === undefined ? parent.exp : now + request.ttl),
    aud: parent.aud, tenant: parent.tenant, principal: parent.principal, mission: parent.mission,
    parent: digest(parentToken),
  };
  if (child.iss !== parent.sub || keyId(signer.identity) !== parent.cnf.jkt ||
      !withinLimits(child, parent)) throw new Error('delegation');
  return seal('grant', signer, child);
}
