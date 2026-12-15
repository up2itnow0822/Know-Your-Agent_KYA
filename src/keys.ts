import { createPrivateKey, createPublicKey, generateKeyPairSync, KeyObject, sign } from 'node:crypto';
import { did, identity, digest, type Identity } from './profile.js';

export interface Signer {
  readonly identity: Identity;
  signMessage(message: Uint8Array): Uint8Array | Promise<Uint8Array>;
}

export function keyId(input: Identity) {
  const { x } = identity.parse(input);
  return digest(JSON.stringify({ crv: 'Ed25519', kty: 'OKP', x }));
}

export function verificationKey(input: Identity) {
  return createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: identity.parse(input).x }, format: 'jwk' });
}

/** Keep key instances in trusted controllers. Use a Signer for managed custody. */
export class AgentKey implements Signer {
  readonly identity: Identity;
  readonly #key: KeyObject;

  private constructor(name: string, key: KeyObject) {
    if (key.asymmetricKeyType !== 'ed25519') throw new Error('Expected Ed25519');
    this.#key = key;
    const { x } = createPublicKey(key).export({ format: 'jwk' });
    this.identity = Object.freeze(identity.parse({ did: name, x }));
  }

  static generate(name: string) {
    return new AgentKey(did.parse(name), generateKeyPairSync('ed25519').privateKey);
  }

  signMessage(message: Uint8Array) {
    return sign(null, message, this.#key);
  }

  backup(passphrase: string): string {
    if (typeof passphrase !== 'string' || passphrase.length < 16) throw new Error('Passphrase too short');
    return this.#key.export({ format: 'pem', type: 'pkcs8', cipher: 'aes-256-cbc', passphrase }).toString();
  }

  static restore(name: string, pem: string, passphrase: string) {
    if (!pem.startsWith('-----BEGIN ENCRYPTED PRIVATE KEY-----')) throw new Error('Encrypted PKCS#8 required');
    return new AgentKey(did.parse(name), createPrivateKey({ key: pem, format: 'pem', passphrase }));
  }
}

export function didDocument(input: Identity) {
  const { did: id, x } = identity.parse(input);
  const ref = id + '#' + keyId(input);
  const publicKeyJwk = { kty: 'OKP', crv: 'Ed25519', x };
  return {
    '@context': ['https://www.w3.org/ns/did/v1', 'https://w3id.org/security/suites/jws-2020/v1'], id,
    verificationMethod: [{ id: ref, controller: id, type: 'JsonWebKey2020', publicKeyJwk }],
    authentication: [ref], assertionMethod: [ref],
  };
}
