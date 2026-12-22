# Agent ID on the command line

Use `agent-id` at a tool's execution boundary. It runs one command per process, signs or checks an application-specific request, and commits decisions to a local SQLite ledger. It opens no HTTP listener. The host application still authenticates users, verifies enrollment, routes requests and performs the actual work.

## Run the native binary

The release targets Linux x86-64 with a compatible glibc, `libgcc_s.so.1`, `libsodium.so.23` and `libsqlite3.so.0`. SQLite must support STRICT tables (3.37 or newer). Verify the archive against a checksum obtained from a trusted source before extracting it into a new directory. The executable runs without Lean, Node.js or a hosted service. The worked example also uses Bash, jq and GNU coreutils.

From the extracted archive run `./agent-id doctor` and `./agent-id demo`. In a source checkout, `make build` produces `.lake/build/bin/agent-id`. Use the pinned Lean and Lake toolchain, GNU Make, GCC, and the same system libraries. `make check` also runs the native acceptance suite.

- `doctor` runs a temporary end-to-end exercise and reports readiness, Lean version and profile. It does not check the health of your live database, key inventory or external services.
- `demo` uses temporary keys and a real temporary ledger. It expects `approval`, `allow`, `challenge`, `exhausted`, then `withdrawn`. The example makes no purchase and sends no traffic.
- Use `agent-id --help` to list commands, `agent-id authorize --help` for a command's inputs and `agent-id --version` for the package version. These commands require neither a ledger nor input. For a ledger named `--help`, pass its absolute path.
- Run `agent-id explain exhausted` to look up a denial code. It returns a JSON object with `reason`, `meaning` and `nextStep` using only that code. It cannot inspect a particular decision, grant permission or change the ledger. Unknown codes exit 2.

## Complete local example

This exercise gives a worker two calls with a cumulative USD 6.00 budget inside a planner's USD 7.00 grant. The resource owner caps each reservation at USD 5.00 and requires an independent approval. The test asks to reserve USD 4.00. It runs all roles locally and simulates the human decision. Use only disposable identities here.

Run the following block as one Bash script from the archive or checkout. It creates a fresh private directory, prints its location and **leaves the local ledger and test keys there** for inspection. Use a temporary environment and dispose of those files after the exercise. Run it without shell tracing. Complete each challenge within 60 seconds.

```bash
(
set -euo pipefail
umask 077
bin="$PWD/agent-id"
if [[ ! -x "$bin" ]]; then bin="$PWD/.lake/build/bin/agent-id"; fi
"$bin" doctor
work=$(mktemp -d)
printf 'Private exercise directory %s\n' "$work"
cd "$work"
db="$PWD/gate.sqlite"

cat > policy.json <<'JSON'
{
  "tenant":"billing", "audience":"https://invoices.example",
  "authority":"did:web:issuer.example", "version":"pilot-1",
  "rules":[{
    "action":"invoice.reserve", "resource":"invoice:42", "method":"POST",
    "principals":["account-7"], "approver":"did:web:reviewer.example",
    "maxCharge":{"currency":"USD","minor":500}
  }]
}
JSON
"$bin" init "$db" < policy.json

enroll_example() {
  local name="$1" role="$2" did="did:web:$1.example"
  "$bin" keygen "$name.key" "$did" > "$name.json"
  jq --arg role "$role" --argjson expiry "$(($(date +%s) + 3600))" \
    '{identity:., role:$role, expiresAt:$expiry}' "$name.json" |
    "$bin" enroll "$db" > "$name.kid"
}
enroll_example issuer authority
enroll_example planner agent
enroll_example worker agent
enroll_example reviewer approver
jq '{kid:.}' worker.kid | "$bin" status "$db" | jq -e '.active == true'

jq '.rules[0] | {action,resource,method}' policy.json > scope.json
jq -n --slurpfile holder planner.json --slurpfile scopes scope.json \
  '{tenant:"billing", audience:"https://invoices.example", principal:"account-7",
    mission:"order-17", holder:$holder[0], scopes:$scopes, calls:3,
    budget:{currency:"USD",minor:700}, depth:1, ttl:300}' |
  "$bin" issue issuer.key did:web:issuer.example > root.json
jq -n --slurpfile grant root.json --slurpfile holder worker.json --slurpfile scopes scope.json \
  '{parent:$grant[0], terms:{holder:$holder[0], scopes:$scopes, calls:2,
    budget:{currency:"USD",minor:600}}}' |
  "$bin" delegate planner.key did:web:planner.example > leaf.json

# Disposable receiver-owned invoice snapshot and trusted price for revision 1.
printf '%s\n' '{"invoice":42,"payee":"Example Supplies","revision":1}' > invoice.json
printf '%s' '{"invoice":42}' > body.bin
body=$(base64 -w0 body.bin | tr '+/' '-_' | tr -d '=')
jq --arg body "$body" '. + {target:"https://invoices.example/42?revision=1",
  contentType:"application/json", body:$body, charge:{currency:"USD",minor:400}}' \
  scope.json > operation.json
"$bin" challenge "$db" < operation.json > nonce.json
jq -s '{chain:.[0:2], nonce:.[2], operation:.[3]}' root.json leaf.json nonce.json operation.json |
  "$bin" present worker.key did:web:worker.example > proposed.json
jq -s '{presentation:.[0], operation:.[1]}' proposed.json operation.json > review.json
"$bin" review "$db" < review.json |
  jq -e '.principal == "account-7" and .approver == "did:web:reviewer.example"'
"$bin" preview "$db" < review.json > preview.json
jq -e '.actor.agent == "did:web:worker.example" and
  (.balances | map({holder,callsRemaining,callsShortfall,budget})) == [
    {holder:"did:web:planner.example",callsRemaining:3,callsShortfall:0,
      budget:{currency:"USD",remainingMinor:700,shortfallMinor:0}},
    {holder:"did:web:worker.example",callsRemaining:2,callsShortfall:0,
      budget:{currency:"USD",remainingMinor:600,shortfallMinor:0}}]' preview.json

# Selected fields for the authenticated staff response, never raw tokens or body bytes.
jq -e --slurpfile invoice invoice.json --slurpfile body body.bin \
  '.resource == ("invoice:" + ($invoice[0].invoice | tostring)) and
   $invoice[0].invoice == $body[0].invoice and
   .target == ("https://invoices.example/" + ($invoice[0].invoice | tostring) +
     "?revision=" + ($invoice[0].revision | tostring))' operation.json >/dev/null
jq --slurpfile invoice invoice.json --slurpfile op operation.json \
  '{invoice:$invoice[0], action:$op[0].action, method:$op[0].method, target:$op[0].target,
    charge:$op[0].charge, principal:.actor.principal, mission:.actor.mission,
    worker:.actor.agent, reviewer:.actor.approver,
    observedAt, proofExpiresAt:.actor.proofExpiresAt, balances}' preview.json

# Simulated approval with disposable keys only, after inspecting the display above.
"$bin" approve reviewer.key did:web:reviewer.example < review.json > approved.json
jq -s '{presentation:.[0], operation:.[1]}' approved.json operation.json > request.json
"$bin" authorize "$db" < request.json > result.json
jq -e '.allowed == true and .reason == "allow"' result.json

# The same request cannot consume another call.
status=0
"$bin" authorize "$db" < request.json > repeated.json || status=$?
[[ "$status" == 1 ]]
jq -e '.allowed == false and .reason == "challenge"' repeated.json

# A fresh proof exposes shortfalls without reserving another call or recording a decision.
"$bin" challenge "$db" < operation.json > next-nonce.json
jq -s '{chain:.[0:2], nonce:.[2], operation:.[3]}' root.json leaf.json next-nonce.json operation.json |
  "$bin" present worker.key did:web:worker.example > next-proposed.json
jq -s '{presentation:.[0], operation:.[1]}' next-proposed.json operation.json |
  "$bin" preview "$db" > shortfall.json
jq -e '(.balances | map({callsRemaining,callsShortfall,budget})) == [
  {callsRemaining:2,callsShortfall:0,
    budget:{currency:"USD",remainingMinor:300,shortfallMinor:100}},
  {callsRemaining:1,callsShortfall:0,
    budget:{currency:"USD",remainingMinor:200,shortfallMinor:200}}]' shortfall.json

jq '{kind:"revoke", value:.actor.grantRefs[0]}' result.json | "$bin" withdraw "$db"
printf '%s\n' '{"after":0,"limit":100}' | "$bin" history "$db" | jq '[.[].event.kind]'
checkpoint=$("$bin" audit "$db" | jq -er '.checkpoint')
"$bin" audit "$db" "$checkpoint"
)
```

The checks cover enrollment, verified context, initial balances, the allowed reservation, refusal of a repeated proof and subsequent budget shortfalls. The selected-field JSON is the receiver's display before signing. The history starts with initialization and four enrollments, followed by an allow, a denial and a withdrawal. Neither preview adds a decision. The final command checks the current audit head. In a real deployment, retain the checkpoint independently.

## Process contract

Invoke the executable directly with a trusted argument list. Fix the executable, subcommand, file path and expected DID in trusted configuration. Never let a caller select a different ledger or signing key. Pass exactly one UTF-8 JSON value on standard input where indicated, close the pipe, and read a single JSON result from standard output. Input is capped at 2 MiB. Each compact signed token is limited to 12,288 bytes. `--help` prints plain text. Preserve JSON string quoting when passing grants, key IDs and challenges between processes. Omit absent optional fields. Keep tokens and body data out of process arguments, diagnostics and application logs.

**For a single operation require an `authorize` exit status of 0 and a parsed result with `allowed` equal to the boolean `true`.** A single denial returns JSON and status 1. For a batch, require status 0 and check the decision for each item as described below. Input, command and other execution errors normally return status 2 with diagnostics on standard error. Treat all exceptions, malformed output, signals and timeouts as no permission. Only `authorize` and `batch` make authorization decisions.

| Command after `agent-id` | Standard input | Successful output |
| --- | --- | --- |
| `explain REASON` | None | Local guidance on a denial, including the next operator action |
| `keygen KEY DID` | None | Creates a new seed file and returns the public identity `{did,x}` |
| `public KEY DID` | None | Returns the public identity for the supplied name and key |
| `document KEY DID` | None | Returns a DID document with a JWK verification method and authentication and assertion references |
| `init DB` | Full policy as above | Creates a new ledger and returns `{"status":"ok"}` |
| `policy DB` | Full replacement policy with the same tenant and audience and a different version | Updates policy and invalidates outstanding challenges |
| `enroll DB` | `{identity,role,expiresAt}` | Key ID as a JSON string. Expiry is an absolute Unix timestamp in seconds |
| `status DB` | `{kid}` | Returns `pin`, `disabled`, `retired` and `active` for an enrolled key |
| `inspect DB` | `{chain}` from private broker records | Local administration only. Returns counters and stops on that supplied path. See [worker rotation](rotation.md). |
| `issue KEY DID` | `{tenant,audience,principal,mission,holder,scopes,calls}` with optional `ttl`, `depth`, `budget` | Root grant as a compact signed JSON string |
| `delegate KEY DID` | `{parent,terms}`. Terms require `holder`, `scopes`, `calls` and optionally `ttl`, `depth`, `budget` | Signed child grant |
| `challenge DB` | Operation | One-use nonce as a JSON string |
| `present KEY DID` | `{chain,nonce,operation}` | Presentation containing `chain` and `proof` |
| `review DB` | `{presentation,operation}` | Verified action context including agent, principal, mission, grant references and required approver if configured |
| `preview DB` | `{presentation,operation}` with no attached approval | `{observedAt,proofRef,actor,balances}` with the invocation digest, verified context and remaining allowance for every grant in root-to-leaf order |
| `approve KEY DID` | `{presentation,operation}` | Presentation with a signed `approval` |
| `authorize DB` | `{presentation,operation}` | Decision. An allow includes `actor` and `receipt` |
| `batch DB` | Array of 1–64 objects `{id,presentation,operation}` | Ordered array of `{id,decision}`. Read each decision separately |
| `withdraw DB` | `{kind,value}` | Records a permanent stop in this ledger |
| `history DB` | `{"after":0,"limit":100}` | Array of receipts after the given sequence number, capped at 1,000 per page |
| `audit DB [CHECKPOINT]` | None | Verifies the chain, optionally requires the exact current head, and returns `{count,checkpoint}` |
| `audit-from DB` | Previous audit result `{count,checkpoint}` | Verifies the full chain and the earlier head at that count, then returns the current `{count,checkpoint}` |

### Independent decisions in one process

Use `batch` to avoid launching a separate executable for every operation. Supply 1–64 items within the same 2 MiB total input limit. Assign a distinct short identifier to each item and retain the mapping to its exact operation. Duplicate IDs or malformed input schemas reject the entire input before debits with exit status 2. Each well-formed item goes through the same authorization checks as a single request.

**Exit 0 means processing completed.** Check that the response length and ordered IDs match the request, then execute only items whose corresponding `decision.allowed` is the boolean `true`. A successful command can contain only denials. Each item commits independently in input order. An earlier allow can use the last available quota. If the process stops before returning results, some items may already have consumed a challenge or budget. Reconcile the ledger and independent business records before retrying. Batch IDs are correlation labels, never proof of business idempotency.

### Check continuity after later activity

Record the full output of `audit` in an independently protected system. To check for continuity after later decisions, supply that earlier JSON object on standard input to `audit-from`. The command starts at genesis and checks the earlier checkpoint at its exact sequence number. It returns the verified current count and checkpoint. A mismatch fails with status 2. Investigate any discrepancy before replacing the archived checkpoint.

The following optional exercise runs from the private directory printed above. Set `bin` to the absolute path of the executable first. The exercise saves a checkpoint and submits two already-used presentations after revocation. Both must be denied. The audit should grow by exactly two entries.

```sh
(
set -eu
umask 077
db="$PWD/gate.sqlite"
"$bin" audit "$db" > prior-head.json
jq '[{id:"first",presentation,operation},{id:"second",presentation,operation}]' request.json > batch.json
"$bin" batch "$db" < batch.json > decisions.json
jq -e 'map(.id) == ["first","second"] and all(.[]; .decision.allowed == false)' decisions.json
"$bin" audit-from "$db" < prior-head.json > current-head.json
jq -e --slurpfile prior prior-head.json '.count == ($prior[0].count + 2)' current-head.json
)
```

## Deployment rules

### Enrollment and keys

Use dedicated, local directories owned by the effective user with mode 0700. Use regular, singly linked files owned by that user with mode 0600. Avoid symlinks throughout the path. Use plain local database paths. The native ledger rejects SQLite URI and in-memory names. Create new files with `keygen` and `init` only. Existing files are never replaced by those commands. The native CLI uses **unencrypted 32-byte seed files**. Protect storage, backups and process access accordingly. It does not implement a hardware keystore, an encrypted key container or automatic key recovery. Keep broker, agents, reviewer and ledger under separate administrative control in production.

The key file carries no DID. Supply the same independently verified DID for subsequent commands. Treat a public document as a discovery hint. There is no automatic resolution or trust in the domain. Enroll only after verifying the controller and workload through a trusted channel. Each ledger fixes one role per DID and accepts each key ID once. Use the roles `authority`, `agent` and `approver`. For planned rotation, enroll a new key under the same DID and role and confirm its active status. Retire the prior key before calculating replacement limits. Retiring a planner's key also stops its downstream grants.

Before rotating a worker, compare the current parent and worker grants with `inspect`. Check past reservations and outstanding effects. Delegate from the same surviving parent with ceilings within the remaining consent. A newly issued root has independent counters. The [rotation walkthrough](rotation.md) shows how to preserve the shared limit and verify the old key's retirement.

### Consent, limits and handoffs

The authority establishes consent and selects the principal, tenant, mission and explicit permission tuples. The native CLI does not authenticate the human or obtain user consent. Select one private ledger per tenant and HTTPS audience. The audience is a lower-case DNS origin, such as `https://invoices.example`, without a port, trailing slash, path or query. Use a domain with at least two labels. Supported DIDs use `did:web:` followed by such a domain and optional colon-separated path components of 1–64 letters, digits, underscores or hyphens. The DID limit is 320 characters. Use distinct opaque identifiers. Short IDs are 1–160 characters, start with an alphanumeric and permit letters, digits and `_.:/-`.

- The approver DID must differ from the authority DID. A policy has 1–256 distinct action, resource and method tuples. Each can restrict access to a list of 1–256 principals. Omit `principals` only if the authority can act for any principal under this rule.
- A grant covers 1–16 scopes, 1–1,000,000 calls and up to three handoffs. Depth defaults to zero. A root lasts at most 900 seconds, the default. Child grants inherit the remaining lifetime unless explicitly shortened. The child must reduce depth and can only narrow permissions and ceilings. Submit grants in root-to-leaf order with a distinct holder key at each step. For a direct grant, present a one-element chain and skip delegation.
- Use a positive integer `minor` up to 9,007,199,254,740,991 and a three-letter uppercase `currency`. The application defines minor units and permitted currencies. A rule with `maxCharge` requires an operation charge and funding in the same currency from every grant. For unpriced actions omit the rule's `maxCharge` and the operation's `charge`. Omitting a child's budget removes its monetary authority.
- Each accepted call debits every ancestor and the leaf. Issuing a second root creates a separate allowance even for the same mission. Make issuance idempotent at the broker. Keep any mission-wide aggregate limits there.
- For rules with an approver, call `preview` with the trusted operation and preapproval presentation, then show authenticated staff the receiver's invoice fields, revision, exact charge, verified worker and required reviewer, proof expiry and per-link balances. Never expose tokens or log raw bodies. Check invoice fields against the actual request and trusted business records for that revision. Authenticate the reviewer independently before allowing `approve`. If the rule omits `approver`, send the proposed presentation directly to `authorize`. Unrequested approvals are refused.

`preview` verifies current eligibility and reads all balances in one transaction. `observedAt` is Unix seconds. Each balance has `grantRef`, the holder DID, `callsRemaining` and `callsShortfall` of zero or one. A funded link also has `budget` with `currency`, `remainingMinor` and `shortfallMinor` for this exact charge. Zero is a remaining balance, while an omitted budget means no monetary authority. Rows remain available on dynamic exhaustion. Static policy, challenge, cancellation or other eligibility failures produce no balance rows. An error leaves the work paused.

Present each link separately. The root and leaf constrain the same operation, so adding their balances or shortfalls is misleading. Pause if any row is short. Preview reserves nothing and grants no permission. The proof expiry is only an upper bound, and the challenge or a key may expire sooner. `review` returns verified context without balances when the request fits. On dynamic exhaustion it exits 2 with `exhausted`. Use `preview` on the proposal before approval to identify the limiting grant.

An authenticated reviewer may approve this exact action, request a change, or decline. A changed amount, recipient, revision or other bound input requires a new operation, challenge and proof followed by a fresh preview. Decline or cancellation never invokes the signing command. Implement those choices in the staff service and apply the appropriate withdrawal when cancelling authority. Sign only an explicit approval of the displayed action, then call `authorize` at execution to check current state again.

### Bind the operation at the receiving tool

Derive `action`, `resource`, `method`, `target`, `contentType`, `body` and any `charge` from the actual routed request and trusted pricing data. Do not accept the caller's operation as evidence of what the application will execute. Methods are GET, POST, PUT, PATCH or DELETE. Supply a full HTTPS target under the configured audience, including its path and exact query, up to 2,048 visible ASCII characters. Exclude whitespace, backslashes, double quotes, angle brackets and the fragment marker. Normalize consistently before signing and include every decision-relevant parameter. Keep the original body bytes unchanged. Encode them as unpadded base64url, with an empty string for zero bytes. The decoded limit is 1 MiB. Content types are `application/json`, `application/octet-stream` or `text/plain` without parameters.

The challenge, invocation and approval windows are at most 60 seconds. A grant expiring earlier shortens its proof window. An outstanding challenge can expire before the proof. A policy change invalidates prior challenges, even when the same tuple remains allowed. Receipt of an approval is never sufficient to release work. Verify again at execution time with `authorize`.

## Handling refusals and recovery

A denial recorded by the gate never spends a grant's remaining allowance. An absent or unreadable response can follow a committed authorization. [Reconcile the reservation](reconciliation.md) with the tool's business records before retrying. Use a durable business idempotency key for each effect.

| Reason | Operator action |
| --- | --- |
| `invalid`, `untrusted`, `delegation` | Check the signed format, enrolled roles, current keys, grant order and parent restrictions |
| `wrong_context`, `operation`, `policy` | Reconcile the trusted route, tenant, request bytes, amount and applicable rule |
| `approval` | Obtain independent review for this exact invocation if required |
| `expired`, `challenge` | Check clocks, current pins and unused challenges. Renew evidence only for still-authorized work |
| `withdrawn`, `exhausted` | Stop the job. Consult the issuer about its current consent and usage |
| `unavailable` | Keep execution paused while checking storage, time, contention and ledger continuity |

To withdraw authority, send `{"kind":"cancel","value":"order-17"}` to `agent-id withdraw DB`. Substitute `retire` with a key ID, `disable` with a DID, `revoke` with a grant reference, or `disablePrincipal` with a principal ID as needed. A committed stop is permanent in this ledger. It applies to subsequent decisions. Independently recall work that has already reached another service.

Keep the ledger on a private local filesystem with working locks. Monitor disk, clock, challenge rate and contention. Every command that accesses an existing ledger uses a write transaction, including history and audit. The live challenge limit is 4,096. A clock rollback below the last committed timestamp blocks service. Route all workers to a single authoritative ledger.

Page through `history` using the last sequence as `after`. A checkpoint passed as a positional argument to `audit` must match the exact current head. For an earlier head, use `audit-from` and its full JSON input. Take consistent SQLite backups or stop writers before copying the database. Protect backup confidentiality. Before resuming a restored ledger, verify it against the expected checkpoint, reconcile usage and withdrawals with external records and keep older copies offline. See the [operations checklist](../SECURITY.md) and [wire profile](profile.md).
