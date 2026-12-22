export { AgentKey, didDocument, keyId, type Signer } from './keys.js';
export {
  AgentGate, doctor, type Actor, type Receipt, type Decision, type Withdrawal,
  type BatchItem, type BatchResult, type Checkpoint, type Preview, type PreviewBalance,
} from './gate.js';
export { approve, describe, present } from './operations.js';
export { delegateGrant, issueGrant } from './grants.js';
export { verifySignature, type Kind } from './wire.js';
export type {
  Amount, Authority, Grant, GrantRequest, Identity, Operation, Policy, Presentation, Role, Scope,
} from './profile.js';
