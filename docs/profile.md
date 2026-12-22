# WebMCP ID 2 wire profile

The Lean 4 `AgentId` library and [native `agent-id` CLI](native.md) make the authorization decision. The optional Node.js 24 client signs messages, computes operation hashes and calls the same CLI for verification and storage. Use one authoritative ledger per tenant and audience.

This application profile uses compact JWS and JWT conventions. It makes no claim of OAuth, DPoP, HTTP Message Signatures or W3C VC conformance. Keep the transport's authentication and authorization requirements in force.

## Keys and trust

An identity is a pair of a stable `did` and an Ed25519 public key `x` (32 bytes, unpadded base64url). The supported did:web subset uses a lowercase ASCII DNS name with at least two labels and optional colon-delimited path segments of letters, digits, underscore and hyphen. No ports or percent escapes. Names must be canonical before signing. The key identifier is the RFC 7638 SHA-256 thumbprint of the UTF-8 JSON object below with the actual public value substituted.

```json
{"crv":"Ed25519","kty":"OKP","x":"<public value>"}
```

The broker signs the root. A registered agent signs a handoff or invocation. A separate approver signs a review when required. The gate selects a key only from its own database by thumbprint, exact DID and role. The Lean implementation uses libsodium for Ed25519 point validation and signatures. Enrollment binds one key to one DID and one role within a deployment. Rotation uses new key material. Provision independent keys between tenants to limit correlation.

## Encoding and limits

Encode each compact token as three unpadded base64url segments separated by ASCII periods. The first two segments contain the UTF-8 protected header and payload. Ed25519 signs the first two encoded segments together with the intervening period. The third segment contains the 64-byte signature. Each complete token is at most 12,288 bytes.

The gate reconstructs the exact signing input from the schema. Use compact JSON with the field order below, no extra fields, no whitespace between fields and ordinary unsigned decimal integers. Omit absent optional fields entirely. Keep array order. This ordering is specific to this profile. A token reference is the unpadded base64url SHA-256 digest of all three segments including the periods. Hashes, key identifiers, random token IDs and challenges are 32 bytes each, encoded as 43 base64url characters.

The header always has three fields in this order.

```json
{"alg":"Ed25519","typ":"webmcp-grant-v2+jwt","kid":"<thumbprint>"}
```

Select the type and suffix from the table. Every payload starts with `iss`, `aud`, `tenant`, `iat`, `exp`, `jti`. Append the fields shown in order. A trailing question mark in the table marks an optional field and is never part of its name.

| Type | Fields after the common prefix | Maximum lifetime |
| --- | --- | --- |
| `webmcp-grant-v2+jwt` | `sub`, `cnf`, `principal`, `mission`, `scopes`, `calls`, `budget?`, `depth`, `parent?` | 900 seconds |
| `webmcp-invocation-v2+jwt` | `grant`, `operation`, `nonce` | 60 seconds |
| `webmcp-approval-v2+jwt` | `proof`, `operation` | 60 seconds |

- `iss` identifies the signing DID. `aud` is the receiving HTTPS origin with a lowercase DNS name, no port and no trailing slash. `tenant` selects the enrolled domain within that origin. The gate checks both against trusted configuration. `iat` and `exp` are Unix seconds and must satisfy `0 < iat ≤ now < exp`. Generate a fresh random `jti` for each signed statement.
- Short identifiers use 1–160 ASCII characters. Start with a letter or digit and continue with letters, digits or `_.:/-`. These limits apply to tenant, principal, mission, policy version, action and resource. Prefer opaque values to human identifiers.
- Each scope contains `action`, `resource`, `method`, in that order. Supported methods are GET, POST, PUT, PATCH and DELETE. Match the entire tuple. A grant carries 1–16 scopes. Local policy has 1–256 unique scope tuples and may restrict each to 1–256 named principals.
- Each amount contains `currency`, `minor`, in that order. Use a three-letter uppercase currency and 1–9,007,199,254,740,991 integer minor units. Agree on the permitted currencies and decimal precision outside the wire format.

## Grant chains

A root grant binds the authority's decision about a `principal` and a `mission` to a holder. The holder's DID is `sub`. Its thumbprint is the sole `jkt` member of `cnf`. The root omits `parent`. A child contains the full parent token reference in `parent` and must be signed by that parent's holder key. The delegated issuer must match the parent holder DID.

A presentation contains one to four grants in root-to-leaf order. Every holder key must be distinct. Each handoff preserves tenant, audience, principal and mission. Each child's validity window must lie inside the parent's. Depth ranges from zero to three and decreases on every handoff. The default depth is zero. Each child may only request a subset of the parent's scopes and at most the parent's call allowance, with `calls` between 1 and 1,000,000.

A funded child must use its parent's currency and stay within the parent's budget. A grant without a budget confers no monetary authority. All grants in the chain must cover a priced operation. A rule with a per-call `maxCharge` requires a `charge` in the same currency. A rule without `maxCharge` requires that `charge` be absent. The receiver supplies the amount to check using trusted business logic.

## Operation binding

- Construct the operation independently at the tool. Use fields in this order — `action`, `resource`, `method`, `target`, `contentType`, `body`, `charge?`. The digest is the SHA-256 of the compact UTF-8 representation after replacing the body as described below.
- The full HTTPS target includes the query string. Lean checks the configured origin followed by a slash, visible ASCII, a maximum of 2,048 characters and no fragment marker, backslashes, double quotes or angle brackets. It does not normalize path components. The Node client also checks canonical URL serialization. Construct one unambiguous URL after routing and before signing. Include any other decision-relevant inputs in the signed body.
- `contentType` must be exactly `application/json`, `application/octet-stream` or `text/plain`, without parameters.
- Pass the original body **bytes** as unpadded base64url in a Lean operation, or as a `Uint8Array` in Node. The limit is 1 MiB before encoding. In the digest input replace the body with the SHA-256 digest of those bytes, encoded as unpadded base64url. Lean's `intent` returns the resulting operation hash. Node's `describe` also returns the digest input fields. Exclude its extra `hash` field from the digest.

### Operation test vector

For the exact 14 UTF-8 bytes `{"invoice":42}` with no newline, the Lean operation uses `"body":"eyJpbnZvaWNlIjo0Mn0"`. The following line already contains the body digest. Hash it exactly once without a trailing newline.

```json
{"action":"reserve","resource":"invoice:42","method":"POST","target":"https://invoices.example/42?revision=1","contentType":"application/json","body":"9AD6MIUeK5_t62gEAO0C46TvDUQVtQuVEUPH68WB5Ec","charge":{"currency":"USD","minor":400}}
```

The expected operation hash is `azAkN2dzq_eLytwqTAFGt8R8clFbfW9GLXcr_-M8G_A`.

## Presentation and review

A presentation has `chain` (an array of compact grants), `proof` (the compact invocation) and optionally `approval`. The invocation binds the leaf token hash, operation digest and gate nonce. It must be signed by the leaf holder and cannot outlive the leaf. If required, the approval binds the invocation hash and operation digest and must fit the invocation's time window. The gate checks the reviewer's role and configured DID. A rule without an approver rejects extraneous approval.

The signing helpers construct evidence. Only the resource gate verifies the entire chain against current state. `review` returns context for a reviewer without checking the final approval or consuming authority. `proofExpiresAt` gives an upper bound for that proof. The challenge or a pin may expire sooner. Only a fresh, successful authorization permits the operation.

### Preview before approval

`preview` takes the same operation and presentation as `review`, with `approval` omitted. Use it only inside a trusted receiving service. It verifies the signatures, grant chain, operation, policy, challenge and withdrawals. A statically inadmissible charge or an ineligible request produces no balances. For an eligible request it reports even a depleted allowance, so the reviewer can identify which grant is short. Existing `review` and `authorize` behavior is unchanged.

The snapshot contains `observedAt` in Unix seconds, the invocation digest `proofRef`, `actor` and an ordered `balances` row for each grant in the submitted chain. A row contains `grantRef`, the `holder` DID, `callsRemaining` and `callsShortfall` (one when out of calls, otherwise zero). A funded row includes `budget` with `currency`, `remainingMinor` and `shortfallMinor` for this specific action. An omitted budget confers no spending authority. A funded row can have zero remaining. Each grant independently constrains the same operation. Never add rows together.

The snapshot contains no approval, permission or receipt. It preserves unexpired challenges, live grant usage and all event history. Normal clock checks still apply. Expiry cleanup may remove expired challenge and usage records from the ledger. The service must match the displayed business record to its trusted route, price, recipient and operation. A reviewer can request a change or decline without signing. A change requires a fresh operation proof. Always call `authorize` at execution because another worker can spend capacity immediately.

### Local inspection during a handover

`inspect` accepts only `{chain}`, with one to four compact grants in root-to-leaf order. The operator already has administrative ledger access. The gate checks tenant, audience, current authority, time, signatures, enrollment roles and exact keys, links and delegation constraints. The last holder must have an unexpired matching agent pin. Any invalid input, expired grant or pin, or unverifiable link fails the whole request. Permanent withdrawals can still be reported while this evidence is current. A surviving parent can be submitted separately.

The report contains `observedAt`, `authority`, `authorityKeyId`, `principal`, `mission`, `grants` and `stops`. A grant row contains `grantRef`, `holder`, `holderKeyId`, `expiresAt`, `callsRemaining` and optionally `budget` with `currency` and `remainingMinor`. Each applicable stop records its `kind`, target `value` and first affected reference `fromGrant`. A stop affects the suffix from that row onward. A repeated target of the same kind appears once at its earliest affected row. Stop ordering has no significance.

No operation, proof, nonce or approval is required for this private report. It makes no operation-specific policy decision and never asserts proof of possession by the last holder. The counters describe usage even when a stop makes the path unusable. An empty stop list cannot establish permission or identify unsubmitted siblings. Keep the report inside the administrative boundary.

## Transaction boundary

Verification runs synchronously under SQLite BEGIN IMMEDIATE. The gate reads current policy, checks time, pins, signatures, handoffs, local rules, nonce, cancellations and remaining quota. A decision can consume its nonce only once. A successful decision increments the call count and cumulative charge for every link and records an allow receipt before committing. A denial does not debit quotas or consume the nonce. Missing or unusable state cannot return an allow.

The CLI can accept an array of 1–64 independent requests in a single `batch` command. Each item carries a unique short `id`, a `presentation` and the expected `operation`. The ID correlates the ordered result with the request and is outside the signature. Each item has its own transaction. Check the corresponding decision before each operation and reconcile any partial completion independently. See the [batch contract](native.md#independent-decisions-in-one-process).

Grant identity for revocation and accounting is the SHA-256 reference of the entire signed grant. A second root issuance creates an independent allowance. Mission withdrawal is shared by all roots carrying that mission ID in this database. Issuers must generate distinct opaque mission identifiers and preserve root issuance idempotency.

### Capture references before submission

`references` reads the same 1–64 item array as `batch`. It checks the item schemas, distinct short IDs and invocation encoding using the native compact decoder. The decoder checks the header, payload and signature length. It does not authenticate the invocation. Extraction does not evaluate grants, check an approval, validate the supplied operation against the proof or access the ledger.

On success each item produces only `{id,proofRef}` in input order. The digest covers the exact compact invocation, including its two periods, with the same encoding as the first allow receipt reference. Adding approval leaves that digest unchanged. Repeated proof references make recovery ambiguous. Extraction fails on them or on a decoding error with exit 2 and no result. This extra rule applies only to extraction. A `batch` can still include repeated presentations under different IDs and decide each one independently.

## Storage and receipts

Lean uses one strict SQLite table, `agentid_ledger`, with keys, values and optional expiry. The `agentid_expiry` index covers expiring rows. It stores the policy, a random revision, high-water clock, key pins, DID roles, withdrawals, challenges, usage and event history. Each transaction reloads the policy. Updating it changes the revision, invalidating outstanding challenges. A revision change alone does not withdraw existing grants.

Lean receipts contain `event` and `hash`. The hash covers Lean's compact JSON encoding of the event, including `id`, `seq`, `atTime`, `policy`, `kind`, `reason`, `refs` and `previous`. Sequence 1 records initialization. For an allow, `refs` begins with the proof digest, then the grant references in root-to-leaf order. The actor's `grantRefs` holds only the grant references. The initial previous hash is SHA-256 of `webmcp-id/lean/v2/audit`.

Retain checkpoints in a separate protected system. The hash chain by itself cannot establish continuity if the entire history is replaced. The optional Node adapter uses the same native ledger, receipts and checkpoint format. `audit DB CHECKPOINT` requires an exact current terminal hash. `audit-from DB` rechecks from genesis, verifies an earlier protected `{count,checkpoint}` at that sequence and reports the current verified head.

`reservations DB` takes `{anchor,proofRefs}` on standard input. The anchor is a protected `{count,checkpoint}` from this ledger. Supply 1–64 distinct proof digests in the same format as `preview.proofRef`. The command checks the entire history, including records before the anchor, and returns `{head,results}` in input order. A `matching_allow` row has `proofRef`, `status`, `decisionId` (the event ID) and `sequence`. A `no_matching_allow_through_head` row has only `proofRef` and `status`. Denial receipts omit the proof digest. An invalid request, failed audit or second allow for a requested digest fails the whole query. Like an audit, this transaction maintains the ledger clock. It leaves challenges, grant balances and receipt history untouched.

## Scope of the Lean proofs

`AgentId/Model.lean` proves properties of three pure functions.

* A successful `debit` increments usage by the specified amounts within both limits. After consuming the last call, a further debit under that call cap fails.
* For the same limits, usage and charge, `capacity` reports zero call and monetary shortfalls exactly when `debit` succeeds. After a successful debit, adding one call and the charge back to the remaining allowances recovers their earlier values.
* A successful `narrower` check ties the child issuer to the parent holder and preserves tenant, audience, principal and mission. The child's call limit and time window fit within the parent's and depth decreases. Every child permission belonged to the parent. Any child budget has the parent's currency and stays within its amount.

`AgentId/Batch.lean` proves that projecting the IDs from a successful `batchReferences` result gives exactly the input ID sequence. That theorem covers order and cardinality. Tests compare the extracted references with preview results and actual allow receipts.

These theorems concern the individual transitions under their stated hypotheses. They do not prove the entire authorization or persistence process. The parser, cryptography, native bindings, database, clock, caller identity and downstream execution remain outside those theorems.
