# From verified enrollment to retirement

Design and operating model reviewed on 15 December 2026 UTC. The receiving service and the issuing organization each have duties. The [native guide](../native.md) covers the local commands.

## Who establishes each fact

| Fact | Who establishes it | What the gate can check |
| --- | --- | --- |
| Accountable operator or sponsor | The organization that onboards the workload | A trusted administrator enrolled a particular public key, identifier, role and expiry. Proofing records stay in the organization's directory. |
| Runtime identity | Deployment platform, workload identity service and signer | The current holder signed using a key allowed for its role and DID. Workload integrity and model behavior require separate controls. |
| Principal and mission | A broker that authenticates the human or service and validates its authority to delegate | The root signature covers an opaque principal and mission. Child grants preserve both. Policy may restrict the allowed principals. The gate has no directory of proofed people. |
| Operation and price | Receiving tool, using its actual route, request bytes and trusted price calculation | The signed digest matches the expected action, resource, method, URL, content type, body and any charge. |
| Independent approval | A separately operated review service | The configured approver signed this invocation and operation. The review service owns reviewer authentication, display accuracy and evidence of the human decision. |
| Effect and settlement | Business application | A decision identifier lets the application associate its records with permission to proceed. The gate cannot observe whether the payment settled. |

[NIST SP 800-63A-4](https://pages.nist.gov/800-63-4/sp800-63a.html) describes human identity proofing and enrollment. Use an appropriate proofing process when the business requires an identified human. For workloads, [SPIFFE](https://spiffe.io/docs/latest/spiffe-about/spiffe-concepts/) describes a separate trust domain and credential model. A human sponsor, a cloud principal and the agent currently holding a signing key can all differ.

## Key lifecycle

1. **Provision.** Assign the agent a stable, non-recycled name. Establish the controller, authorized role and runtime through trusted onboarding. Check possession of the intended key through that process. The local enrollment command validates and records public data. It does not authenticate the administrator or challenge the new workload. Restrict administrative access accordingly.
2. **Enroll.** Use separate keys for the authority, workers and reviewer. The ledger binds a thumbprint once and fixes the role of each DID. A public document can help locate a candidate key. A trusted operator must approve the binding, expiry and rotation schedule. Use separate credentials per tenant where cross-tenant correlation matters.
3. **Rotate.** Pause dispatch and issuance. Enroll the replacement key for the same DID and role and verify its active status. Retire the previous key, reconcile final counters and outstanding work, then issue replacement grants within the remaining consent. Existing grants bind a particular holder key. A new key cannot inherit them just by reusing the name. Retire a suspect key immediately, including intermediate signing keys.
4. **Withdraw.** Retire a key by thumbprint, disable a DID, revoke one grant by signed grant reference, cancel a mission or disable a principal. These are distinct persistent stops. A committed withdrawal affects subsequent local checks, including descendants. It cannot recall a decision already committed or an effect already dispatched. Stop the issuer and recall downstream jobs separately.
5. **Retain evidence.** Keep public key history, sponsor changes and business records under retention rules in trusted systems. Protect private signing keys separately. The native CLI writes unencrypted seed files in private directories. Use encrypted storage or a managed signer for deployment. Do not give a model access to the key files.

### Which work stops when a key retires

In a local two-worker trial on 22 December 2026, a retired worker could no longer preview its grant, and its previously approved operation was denied. Its replacement had a valid key and a new USD 6.00 leaf grant, while the common parent retained only USD 1.00. After a mission cancellation the replacement key still appeared active. The operator needed a private view of the submitted grants before proposing more work.

The following first-party references were checked on 22 December 2026. [Microsoft Entra](https://learn.microsoft.com/en-us/entra/agent-id/manage-agent-identities-admin) exposes identity status and permissions. Its [blueprint administration](https://learn.microsoft.com/en-us/entra/agent-id/manage-agent-blueprint) shows affected children. [SPIFFE's Workload API](https://spiffe.io/docs/latest/spiffe-specs/spiffe_workload_api/) delivers updated identities as complete sets. [Auth0 Connected Accounts](https://auth0.com/docs/secure/call-apis-on-users-behalf/token-vault/connected-accounts-for-token-vault#manage-connected-accounts) distinguishes removing stored credentials from revocation at the external provider.

KYA checks the exact submitted path. Its gate has no directory of all issuances, and it cannot withdraw access from an external provider. Keep the issuance inventory at the broker, verify the replacement signer in its own runtime and handle provider revocation separately. Inspect the stopped path while it is still verifiable. An expired grant or enrollment requires independent records for reconciliation.

## Consent that survives a handoff

Suppose a user permits a planner to reserve up to USD 7.00 on invoice 42. The planner grants a worker USD 6.00 and two calls. The tool caps each call at USD 5.00 and requires review. A USD 4.00 reservation leaves USD 3.00 in the parent and USD 2.00 in the child. A sibling can spend only from the shared remainder. Issuing another independent root would create another allowance. The broker must prevent accidental reissuance and enforce any mission-wide total across roots.

Before issuance, show the accountable party the selected tool, allowed actions and resources, currency and maximum total, per-call limit, number of calls, period of validity, onward delegation rules and revocation route. Obtain new authority when those terms change materially. Record the consent version outside the signed payload if it contains personal information.

For an action requiring separate review, use `preview` for a proposal without an approval, or `review` for context alone. Display the verified principal, worker, mission and expiry alongside a trusted rendering of recipient, amount, revision and effect. Authenticate the reviewer independently. A [WebAuthn authentication assertion](https://www.w3.org/TR/webauthn-2/) can support that authentication step. The application must separately record the reviewer's decision over the displayed transaction. Sign only that invocation and operation. A changed operation or expired proof needs a new review. Run `authorize` immediately before execution because the policy, pins, challenge, balances or withdrawal state may have changed.

### Shared budgets and review decisions

On 22 December 2026, a two-worker KYA exercise produced `exhausted` for two different reasons. One worker exceeded its own remaining allowance. The other could cover its own charge but the shared parent could not. The receiving service needed to explain the constraint before requesting approval. The added preview shows the submitted path only, with a timestamp and a row for each grant. It creates no reservation.

Three first-party references informed this design. [Azure API Management](https://learn.microsoft.com/en-us/azure/api-management/llm-token-limit-policy) groups usage by counter key and can expose estimated remaining tokens. KYA reads the actual ledger at a point in time. The [OpenAI Agents SDK](https://openai.github.io/openai-agents-python/human_in_the_loop/) exposes the proposing agent, tool and arguments for human decisions. [LangChain](https://docs.langchain.com/oss/python/langchain/human-in-the-loop) distinguishes approval, editing and rejection. In KYA the approval always covers one invocation. A change starts a fresh proposal, and a rejection produces no approval signature.

## Durability, recovery and privacy

### From a lost decision to a business record

In a 22 December 2026 trial using KYA 2.3.0, an operator matched two missing responses using three ledger calls and 11 jq invocations across six filters. The protected checkpoint covered event 3. Two pages took the operator through event 6. One request had a reservation with no downstream confirmation. The other had no matching allow. Both remained paused. In a separate trial the walkthrough printed `true` after a reservation and again after its refused replay. The checks passed, but identifying the individual decisions required reopening the files.

First-party references checked on 22 December 2026 distinguish several kinds of identifiers. [OPA decision logs](https://www.openpolicyagent.org/docs/management-decision-logs) expose a decision ID and support masking sensitive fields. [CloudTrail event history](https://docs.aws.amazon.com/awscloudtrail/latest/userguide/view-cloudtrail-events-console.html) supports filtering by event ID. Stripe provides a [request ID](https://docs.stripe.com/api/request_ids) for a specific request and documents separate [idempotency keys](https://docs.stripe.com/api/idempotent_requests) for repeat submissions. These are examples of operating practices. KYA has no payment processor or external log index.

In KYA the same invocation can produce several decisions. Retain the proof reference before submission in case the response is lost. A received decision ID identifies one recorded decision. The local `reservations` lookup searches for an allow by proof reference and reports the head it verified. Keep the stable business key in the receiving tool. Only the business system can link that key to the actual outcome.

### Operating requirements

- **Decisions.** An allow commits challenge consumption, every applicable ancestor debit and an audit entry together. A refused operation leaves its challenge and allowance available within the original constraints. Missing state, lock failures, invalid input and other errors must never trigger execution. Some errors occur before a receipt can be written.
- **Retries.** A used challenge is refused on a repeat submission. A batch ID correlates a result with its request within one batch. The gate does not cache business outcomes by that ID. Use a durable application journal and downstream idempotency. A lost process response can follow an already committed debit. Reconcile before retrying.
- **Recovery.** Use a quiescent copy or a [SQLite-consistent backup](https://www.sqlite.org/backup.html). Archive event counts and hashes independently after commits. Check a saved prefix using `audit-from` when later entries are expected. Compare the exact terminal hash using `audit` when a known final state is required. A saved prefix gives no assurance about unarchived suffixes or the correctness of all current balances. Verify withdrawals, outstanding work and external effects before resuming from a restore.
- **Privacy.** Store opaque, purpose-specific identifiers. The native database holds policy, key pins, decision events and operational state. Keep raw grants, request bodies and prompts out of logs. Treat digests as potentially linkable, particularly for predictable identifiers. Restrict history access and keep the identity mapping and checkpoint archive under separate control. Review retention needs before the append-only record grows.

### Before the response can go missing

On 22 December 2026 a first-time integrator tried a KYA 2.4.0 archive with two approved batch items. The service's item IDs differed from its business keys. The integrator extracted the exact compact proof bytes, computed a digest, converted hex to bytes, encoded those bytes as unpadded base64url and joined the result to business records before sending. Preview rejected an approved presentation as designed. Reconstructing a proposal without the approval gave the same reference as the manual conversion. The integrator discarded the actual batch response and matched two allows to the correct business keys using the saved file.

Three first-party references checked on 22 December 2026 informed the design.

- [Microsoft Graph JSON batching](https://learn.microsoft.com/en-us/graph/json-batching) uses IDs to correlate results that may return in a different order. KYA preserves request order. Its separate business-key list can arrive in a different order.
- [Amazon SQS batch entries](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/APIReference/API_SendMessageBatchRequestEntry.html) distinguish the request-local entry ID from a FIFO message deduplication ID. A KYA item ID likewise has meaning within one batch.
- [Google AIP-155](https://google.aip.dev/155) discusses idempotent request handling and returning the previous result for a duplicate. The business application must own that guarantee. Once a KYA allow consumes the challenge, replaying that proof cannot reserve another call.

These distinctions support extracting references from the actual prepared batch without calling a live ledger. Preserve the association with each business key before sending, and require the same saved bytes for submission. A reference alone establishes no grant, signature, idempotency guarantee or downstream effect.
