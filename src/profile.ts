import { createHash, randomBytes } from 'node:crypto';
import { z } from 'zod';

export const digest = (data: string | Uint8Array) => createHash('sha256').update(data).digest('base64url');
export const randomId = () => randomBytes(32).toString('base64url');
export const seconds = () => Math.floor(Date.now() / 1000);
export const lifetime = 900;
export const freshness = 60;
export const integer = z.number().positive().int().safe();
export const time = integer.max(253402300799);
export const id = z.string().max(160).regex(/^[A-Za-z0-9][A-Za-z0-9_.:/-]*$/);
export const hash = z.string().length(43).refine(s => Buffer.from(s, 'base64url').toString('base64url') === s);

function dns(name: string): boolean {
  const labels = name.split('.');
  return name.length <= 253 && labels.length >= 2 && /[a-z]/.test(labels.at(-1)!) &&
    labels.every(s => /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(s));
}

export const did = z.string().max(320).refine(value => {
  const [scheme, method, host, ...parts] = value.split(':');
  return scheme === 'did' && method === 'web' && !!host && dns(host) &&
    parts.every(s => /^[A-Za-z0-9_-]{1,64}$/.test(s));
});
export const origin = z.string().max(261).refine(value =>
  value.startsWith('https://') && dns(value.slice(8)) && URL.canParse(value) && new URL(value).origin === value);
export const target = z.string().max(2048).refine(value => {
  if (!URL.canParse(value) || /[^!-~]|[#\\"<>]/.test(value)) return false;
  const url = new URL(value);
  return origin.safeParse(url.origin).success && url.href === value && !url.username && !url.password;
});

export const identity = z.object({ did, x: hash }).strict();
export const role = z.enum(['authority', 'agent', 'approver']);
export const scope = z.object({
  action: id, resource: id, method: z.enum(['GET', 'POST', 'PUT', 'PATCH', 'DELETE']),
}).strict();
export const amount = z.object({ currency: z.string().regex(/^[A-Z]{3}$/), minor: integer }).strict();
const rule = scope.extend({
  approver: did.optional(), maxCharge: amount.optional(), principals: z.array(id).min(1).max(256).optional(),
});
export const policy = z.object({
  tenant: id, audience: origin, authority: did, version: id, rules: z.array(rule).min(1).max(256),
}).strict();
export const operation = scope.extend({
  target, contentType: z.enum(['application/json', 'application/octet-stream', 'text/plain']),
  body: z.instanceof(Uint8Array).refine(bytes => bytes.byteLength <= 1048576), charge: amount.optional(),
});
export const token = z.string().min(1).max(12288);
const permissions = z.array(scope).min(1).max(16);
export const terms = z.object({
  holder: identity, scopes: permissions, calls: integer.max(1000000), budget: amount.optional(),
  depth: z.number().int().min(0).max(3).optional(), ttl: integer.max(lifetime).optional(),
}).strict();
export const root = terms.extend({ tenant: id, audience: origin, principal: id, mission: id });
// Property order is part of the signed application profile. Zod emits fields in schema order.
const common = { iss: did, aud: origin, tenant: id, iat: time, exp: time, jti: hash };
export const grant = z.object({
  ...common, sub: did, cnf: z.object({ jkt: hash }).strict(), principal: id, mission: id, scopes: permissions,
  calls: integer.max(1000000), budget: amount.optional(), depth: z.number().int().min(0).max(3),
  parent: hash.optional(),
}).strict();
export const invocation = z.object({ ...common, grant: hash, operation: hash, nonce: hash }).strict();
export const approval = z.object({ ...common, proof: hash, operation: hash }).strict();
export const presentation = z.object({
  chain: z.array(token).min(1).max(4), proof: token, approval: token.optional(),
}).strict();

export type Scope = z.infer<typeof scope>;
export type Identity = z.infer<typeof identity>;
export type Amount = z.infer<typeof amount>;
export type Role = z.infer<typeof role>;
export type Policy = z.infer<typeof policy>;
export type Grant = z.infer<typeof grant>;
export type Authority = z.infer<typeof terms>;
export type GrantRequest = z.infer<typeof root>;
export type Operation = z.infer<typeof operation>;
export type Presentation = z.infer<typeof presentation>;

export function current(claims: { iat: number; exp: number }, max: number, now: number) {
  if (claims.iat > now || now >= claims.exp || claims.exp - claims.iat > max) throw new Error('expired');
}
