import { AgentKeyPair } from './crypto.js';
import { DIDWeb } from './did.js';
import { CredentialIssuer } from './credentials.js';
import { AgentManifestBuilder } from './manifest.js';
import { A2AAdapter } from './a2a-adapter.js';
import type {
  IdentityConfig,
  VerifiableCredential,
  CredentialRequest,
  A2AAgentCard,
  AgentManifest,
  DIDDocument,
} from './types.js';

/** Legacy metadata and statements for migration. */
export class WebMCPIdentity {
  private config: IdentityConfig;
  private keyPair: AgentKeyPair;
  private didWeb: DIDWeb;
  private issuer: CredentialIssuer;
  private manifestBuilder: AgentManifestBuilder;
  private a2aAdapter: A2AAdapter;
  private issuedCredentials: VerifiableCredential[] = [];

  constructor(config: IdentityConfig, privateKeyHex?: string) {
    this.config = config;
    this.keyPair = privateKeyHex
      ? AgentKeyPair.fromHex(privateKeyHex)
      : new AgentKeyPair();
    this.didWeb = new DIDWeb(config.domain, this.keyPair);
    this.issuer = new CredentialIssuer(this.didWeb);
    this.manifestBuilder = new AgentManifestBuilder(
      {
        name: config.name,
        capabilities: config.capabilities ?? [],
        paymentMethods: config.paymentMethods,
        operator: config.operator,
        contact: config.contact,
        description: config.description,
        version: config.version,
        did: this.didWeb.getDID(),
      },
      this.didWeb
    );
    this.a2aAdapter = new A2AAdapter(
      this.didWeb,
      this.manifestBuilder,
      this.issuedCredentials
    );
  }

  // ── DID ──

  /** Get the DID identifier */
  getDID(): string {
    return this.didWeb.getDID();
  }

  /** Get the full DID Document */
  getDIDDocument(): DIDDocument {
    const services = [];
    if (this.config.paymentMethods?.length) {
      services.push({
        id: `${this.getDID()}#payment`,
        type: 'AgentPaymentService',
        serviceEndpoint: `https://${this.config.domain}/api/pay`,
      });
    }
    return this.didWeb.generateDocument(services.length ? services : undefined);
  }

  /** Get the URL where this DID document should be hosted */
  getDIDResolutionURL(): string {
    return this.didWeb.getResolutionURL();
  }

  // ── Credentials ──

  /** Issue a verifiable credential */
  async issueCredential(request: CredentialRequest): Promise<{
    credential: VerifiableCredential;
    jwt: string;
  }> {
    const result = await this.issuer.issue(request);
    this.a2aAdapter.addCredential(result.credential);
    return result;
  }

  /** Verify a JWT credential */
  async verifyCredentialJWT(
    jwt: string,
    issuerPublicKey: Uint8Array
  ): Promise<VerifiableCredential> {
    return this.issuer.verifyJWT(jwt, issuerPublicKey);
  }

  /** Verify a legacy object signature */
  verifyCredentialProof(
    credential: VerifiableCredential,
    issuerPublicKey: Uint8Array
  ): boolean {
    return this.issuer.verifyProof(credential, issuerPublicKey);
  }

  // ── Manifest (NAIS 1.1) ──

  /** Get the agent manifest JSON */
  getManifest(): AgentManifest {
    return this.manifestBuilder.toJSON();
  }

  /** Get Express middleware for serving /.well-known/agent.json */
  manifestMiddleware() {
    return this.manifestBuilder.middleware();
  }

  // ── A2A AgentCard ──

  /** Convert to Google A2A AgentCard format */
  toA2AAgentCard(): A2AAgentCard {
    return this.a2aAdapter.toAgentCard();
  }

  /** Get trust signals extracted from issued credentials */
  getTrustSignals() {
    return this.a2aAdapter.getTrustSignals();
  }

  // ── Key Export ──

  /** Export public key as hex (for sharing with other agents) */
  getPublicKeyHex(): string {
    return this.keyPair.exportPublicKeyHex();
  }

  /** Export public key as raw bytes */
  getPublicKey(): Uint8Array {
    return this.keyPair.publicKey;
  }

  /** Export private key hex (for persistence — handle securely!) */
  exportPrivateKeyHex(): string {
    return this.keyPair.exportPrivateKeyHex();
  }
}
