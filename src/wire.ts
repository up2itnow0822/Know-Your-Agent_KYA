import { verify } from 'node:crypto';
import { z } from 'zod';
import { keyId, verificationKey, type Signer } from './keys.js';
import { approval, grant, hash, identity, invocation, token, type Identity } from './profile.js';

const schemas = { grant, invocation, approval };
export type Kind = keyof typeof schemas;
type Claims<T extends Kind> = z.infer<(typeof schemas)[T]>;

function encode(value: unknown): string {
  return Buffer.from(JSON.stringify(value)).toString('base64url');
}

function decode(value: string): unknown {
  return JSON.parse(Buffer.from(value, 'base64url').toString('utf8'));
}

function header(kind: Kind, kid: string) {
  return { alg: 'Ed25519', typ: 'webmcp-' + kind + '-v2+jwt', kid };
}

/** Parsing is only suitable for preparing evidence. It grants no authority. */
export function unpack<T extends Kind>(kind: T, raw: string) {
  const pieces = token.parse(raw).split('.');
  if (pieces.length !== 3) throw new Error('invalid');
  const [head, body, sig] = pieces;
  const { kid } = z.object({ kid: hash }).parse(decode(head));
  const claims = schemas[kind].parse(decode(body)) as Claims<T>;
  const signature = Buffer.from(sig, 'base64url');
  if (signature.length !== 64 || signature.toString('base64url') !== sig ||
      encode(header(kind, kid)) !== head || encode(claims) !== body) throw new Error('invalid');
  return { kid, claims, signature, message: Buffer.from(head + '.' + body) };
}

/** Cryptographic signature check only. All permission decisions belong to the gate. */
export function verifySignature(kind: Kind, raw: string, pin: Identity): boolean {
  try {
    const { claims, message, signature, kid } = unpack(kind, raw);
    return claims.iss === pin.did && kid === keyId(pin) && verify(null, message, verificationKey(pin), signature);
  } catch {
    return false;
  }
}

export async function seal<T extends Kind>(kind: T, signer: Signer, value: Claims<T>): Promise<string> {
  const pin = identity.parse(signer.identity);
  const claims = schemas[kind].parse(value);
  const message = encode(header(kind, keyId(pin))) + '.' + encode(claims);
  const signature = Buffer.from(await signer.signMessage(Buffer.from(message)));
  const raw = message + '.' + signature.toString('base64url');
  if (!verifySignature(kind, raw, pin)) throw new Error('signature rejected');
  return raw;
}
