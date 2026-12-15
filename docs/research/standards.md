# What the standards cover

Primary documents reviewed on 15 December 2026 UTC. WebMCP ID 2 uses a private profile of compact JSON Web Signatures. The references below distinguish existing interoperability mechanisms from local application rules. They confer no compliance or certification claim.

## Separate a name, a proof and a permission

- [W3C DID Core 1.0 §5.3](https://www.w3.org/TR/did/) defines verification relationships for purposes such as authentication, assertion and capability delegation. Selecting the first advertised key cannot establish its intended use. The gate accepts a limited `did:web` name and a role-specific public key pinned by a trusted operator. It never auto-enrolls keys from metadata.
- [W3C Verifiable Credentials Data Model 2.0](https://www.w3.org/TR/vc-data-model-2.0/) distinguishes issuer, holder, subject and verifier. An agent presenting a credential may differ from its subject. The verifier must decide which issuers and evidence are useful. A [Bitstring Status List 1.0](https://www.w3.org/TR/vc-bitstring-status-list/) can communicate suspension or revocation of credentials. Shared spending and local withdrawal still require live authorization state. This gate has no general VC processor or status-list resolver.
- [A2A 1.0.0 §4.4](https://a2a-protocol.org/v1.0.0/specification/) describes discovery via Agent Cards with supported interfaces, skills, security information and optional card signatures. Authenticating a card helps establish who published a description. The receiving application separately decides which actions it will honor.
- [IETF WIMSE AIMS draft 01](https://www.ietf.org/archive/id/draft-ietf-wimse-aims-01.txt) is an informational Internet-Draft dated 2 November 2026, expiring 6 May 2027. It proposes applying existing standards. Sections 6–9 separate identifiers, credentials, provisioning and authentication. Sections 10–12 discuss missions, OAuth, human intervention, privacy, monitoring and policy. Keep identity stable through credential rotation, re-evaluate queued actions at execution and plan how to withdraw authority. Treat this draft as evolving design input.

## Authorization and delegation

| Source | What changes in a tool integration |
| --- | --- |
| [MCP authorization, 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization), [RFC 9728](https://www.rfc-editor.org/rfc/rfc9728) and [RFC 8707](https://www.rfc-editor.org/rfc/rfc8707) | MCP defines optional authorization for HTTP transport. Where supported, follow its protected-resource metadata and resource indicator rules. Keep validation of the actual server's access token. The local grant's HTTPS origin can be coarser than an MCP resource URI with a path. |
| [OAuth Security BCP, RFC 9700 §§2.2–2.3](https://www.rfc-editor.org/rfc/rfc9700) | Restrict privilege, recipients and use of tokens by unauthorized senders. Require the correct tenant and audience, a live holder key and local permissions for every request. |
| [OAuth Token Exchange, RFC 8693 §4.1](https://www.rfc-editor.org/rfc/rfc8693) | The outer `act` identifies the current actor. Prior actors in nested `act` claims are informational. A WebMCP ID handoff uses a separately signed grant referring to its parent. Never translate an actor history directly into an authorization chain. |
| [Rich Authorization Requests, RFC 9396 §2.2](https://www.rfc-editor.org/rfc/rfc9396) | Several fields in an authorization detail can imply every combination of values. Preserve explicit action, resource and method tuples. A grant to read A and write B must never confer write access to A. |
| [OpenID AuthZEN Authorization API 1.0 §5](https://openid.net/specs/authorization-api-1_0.html) | The subject, action, resource, context and decision model is useful for application policy. Derive the relevant facts from authenticated inputs. Keep the final accounting transaction in one place. |
| [OAuth token revocation, RFC 7009 §2.1](https://www.rfc-editor.org/rfc/rfc7009) | Distributed invalidation can take time. If an upstream user withdraws consent, stop future issuance and propagate the withdrawal to the tool's gate. A revoked OAuth token does not send an automatic update to this ledger. |

## Proving the actual call

[DPoP, RFC 9449 §§4.2–4.3](https://www.rfc-editor.org/rfc/rfc9449) binds a proof to an HTTP method and target URI. Its `htu` excludes query and fragment. For a protected resource call the proof also carries the access token hash. A change to an invoice revision in the query or a charge in the body can matter even when the method and path agree. [HTTP Message Signatures, RFC 9421 §2.2](https://www.rfc-editor.org/rfc/rfc9421) allows selected components such as `@target-uri`. Intermediaries and route rewrites affect what values are available at verification time.

The local profile hashes the exact tuple, HTTPS target including query, content type, digest of actual body bytes and optional charge. The holder signs the operation digest, fresh challenge, leaf grant reference and time-bounded context. A separate approval signs the operation digest and invocation reference. Reconstruct the operation independently at the trusted handler. Preserve any standardized transport proof required by the service.

## Keys and encoding

1. [RFC 7515 §3.1](https://www.rfc-editor.org/rfc/rfc7515) supplies compact JWS serialization. [JWT Best Current Practices, RFC 8725 §3](https://www.rfc-editor.org/rfc/rfc8725) calls for algorithm, issuer and audience checks, explicit typing and separate validation rules for different tokens. The private profile fixes header and claim field order and uses distinct types for grants, invocations and approvals. A generic JOSE library may serialize valid JSON in a different order.
2. [RFC 9864 §2.2](https://www.rfc-editor.org/rfc/rfc9864) defines fully specified EdDSA algorithm identifiers, including `Ed25519`. Pin that exact identifier and key type in this profile. Confirm support in the actual JOSE implementation before rollout.
3. [RFC 7638 §3](https://www.rfc-editor.org/rfc/rfc7638) defines a thumbprint over the required public JWK members in a specified order. [RFC 8037 Appendix A.3](https://www.rfc-editor.org/rfc/rfc8037) illustrates the Ed25519 case with `crv`, `kty`, `x`. A thumbprint identifies key material. Enrollment supplies ownership context, role and expiry.

The [lifecycle guide](identity-lifecycle.md) describes which checks remain outside the protocol and how to handle key changes, outages and disputed decisions.
