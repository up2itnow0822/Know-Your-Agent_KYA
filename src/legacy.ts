// Historical statements and discovery metadata. These exports never authorize v2 operations.
export { WebMCPIdentity } from './identity.js';
export { CredentialIssuer } from './credentials.js';
export { AgentManifestBuilder } from './manifest.js';
export { A2AAdapter } from './a2a-adapter.js';
export { DIDWeb } from './did.js';
export { AgentKeyPair } from './crypto.js';

export type {
  DIDDocument,
  VerificationMethod,
  VerifiableCredential,
  AgentAuthorizationClaims,
  AgentCapabilityClaims,
  CredentialClaims,
  CredentialRequest,
  AgentManifestData,
  AgentManifest,
  A2AAgentCard,
  VerificationResult,
  IdentityConfig,
} from './types.js';
