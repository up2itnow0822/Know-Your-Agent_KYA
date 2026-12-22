import Lean

open Lean
namespace AgentId.Cli

def version : String := "2.5.0"

structure Command where
  name : String
  operands : List String := []
  optional : Option String := none
  summary : String
  stdin : String := "None"

def Command.usage (command : Command) : String :=
  String.intercalate " " ("agent-id" :: command.name :: command.operands ++
    command.optional.toList.map (fun arg => "[" ++ arg ++ "]"))

def Command.help (command : Command) : String :=
  "Usage: " ++ command.usage ++ "\n" ++ command.summary ++
    "\nStandard input: " ++ command.stdin

def Command.accepts (command : Command) (count : Nat) : Bool :=
  count == command.operands.length ||
    (command.optional.isSome && count == command.operands.length + 1)

private def commands : List Command :=
  [ { name := "doctor", summary := "Check the native gate using disposable keys and a temporary ledger." }
  , { name := "demo", summary := "Run a disposable native reservation example." }
  , { name := "explain", operands := ["REASON"], summary := "Explain a denial reason as JSON without accessing a ledger." }
  , { name := "keygen", operands := ["KEY", "DID"], summary := "Create a private seed file and return its public identity." }
  , { name := "public", operands := ["KEY", "DID"], summary := "Return the public identity for a seed file and DID." }
  , { name := "document", operands := ["KEY", "DID"], summary := "Return a DID document for a seed file and DID." }
  , { name := "init", operands := ["DB"], summary := "Initialize a new private ledger."
      stdin := "A full policy with tenant, audience, authority, version and rules." }
  , { name := "policy", operands := ["DB"], summary := "Replace policy and invalidate outstanding challenges."
      stdin := "A full policy for the same tenant and audience with a different version." }
  , { name := "enroll", operands := ["DB"], summary := "Enroll a public key and return its key ID."
      stdin := "{identity,role,expiresAt}. Use Unix seconds for expiresAt." }
  , { name := "status", operands := ["DB"], summary := "Look up an enrolled key and its current status."
      stdin := "{kid}." }
  , { name := "inspect", operands := ["DB"], summary :=
      "Local administration only. Read counters and stops on one signed grant path. Never authorizes."
      stdin := "{chain}. Supply 1-4 current grants from root to leaf. See docs/rotation.md." }
  , { name := "issue", operands := ["KEY", "DID"], summary := "Sign a root grant and return the compact token."
      stdin := "{tenant,audience,principal,mission,holder,scopes,calls} with optional ttl, depth and budget." }
  , { name := "delegate", operands := ["KEY", "DID"], summary := "Sign a narrower child grant."
      stdin := "{parent,terms}. Terms require holder, scopes and calls, with optional ttl, depth and budget." }
  , { name := "challenge", operands := ["DB"], summary := "Create a one-use challenge for the supplied operation."
      stdin := "An operation. Supply the exact body bytes as unpadded base64url." }
  , { name := "present", operands := ["KEY", "DID"], summary := "Sign an invocation and return its presentation."
      stdin := "{chain,nonce,operation}. List grants from root to leaf." }
  , { name := "review", operands := ["DB"], summary := "Verify context for a reviewer without consuming authority."
      stdin := "{presentation,operation}." }
  , { name := "preview", operands := ["DB"], summary :=
      "Show verified context and current allowance shortfalls. This does not authorize or reserve."
      stdin := "{presentation,operation}. Use a proposal without an approval." }
  , { name := "approve", operands := ["KEY", "DID"], summary := "Sign the approval and return the updated presentation."
      stdin := "{presentation,operation}." }
  , { name := "authorize", operands := ["DB"], summary :=
      "Reserve one operation. Require exit 0 and allowed=true before execution. A denial exits 1."
      stdin := "{presentation,operation}. Build the operation independently from trusted request data." }
  , { name := "references", summary :=
      "Save ordered {id,proofRef} pairs before submission. No ledger access, signature check or permission."
      stdin := "A ready batch of 1–64 items with unique IDs and distinct invocation proofs. See docs/reconciliation.md." }
  , { name := "batch", operands := ["DB"], summary :=
      "Return independent ordered decisions. Check allowed=true for each item after exit 0."
      stdin := "An array of 1–64 {id,presentation,operation} objects with unique IDs." }
  , { name := "withdraw", operands := ["DB"], summary := "Record a permanent stop in the ledger."
      stdin := "{kind,value}. Kinds are retire, disable, revoke, cancel and disablePrincipal." }
  , { name := "history", operands := ["DB"], summary := "Read a page of receipts."
      stdin := "{after,limit}. Start after sequence 0 and use a limit of at most 1,000." }
  , { name := "reservations", operands := ["DB"], summary :=
      "Find allow decision IDs across verified history. A match cannot confirm execution or authorize a retry."
      stdin := "{anchor,proofRefs}. Use a protected {count,checkpoint} and 1–64 distinct proof digests." }
  , { name := "audit", operands := ["DB"], optional := some "CHECKPOINT", summary :=
      "Verify the receipt chain and return its head. Supply CHECKPOINT to require the exact current head." }
  , { name := "audit-from", operands := ["DB"], summary := "Verify the full chain and a historical checkpoint."
      stdin := "A protected earlier audit result {count,checkpoint}." } ]

def findCommand (name : String) : Option Command :=
  commands.find? (·.name == name)

def help : String :=
  String.intercalate "\n" (["Usage: agent-id COMMAND [ARGS]", "", "Commands:"] ++
    commands.map (fun command => "  " ++ command.usage) ++
    ["", "Run agent-id COMMAND --help for inputs and exit status.",
      "Use one UTF-8 JSON value on stdin when required. See docs/native.md.",
      "Flags: --help, --version"])

def explain (reason : String) : Option Json := do
  let (meaning, nextStep) ← match reason with
    | "invalid" => some ("The operation, evidence format or signature is invalid.",
        "Check the trusted operation, content type, body encoding and input limits, then the signed evidence.")
    | "expired" => some ("A signed statement or enrolled key is outside its validity window.",
        "Check the gate clock and the current keys. Renew only evidence for still-authorized work.")
    | "untrusted" => some ("A signer, holder or authority binding does not match current trust records.",
        "Check the enrolled DID, key, role, grant holder and configured authority.")
    | "withdrawn" => some ("The ledger has stopped a key, identity, grant, mission or principal.",
        "Stop the job and check current consent with the issuer.")
    | "wrong_context" => some ("The tenant, audience or operation target does not match the receiving context.",
        "Check the trusted route, tenant and HTTPS audience.")
    | "delegation" => some ("A handoff does not link to its parent or fit within the parent grant.",
        "Check root-to-leaf order, parent references, holder keys and grant restrictions.")
    | "policy" => some ("The scope, principal or charge is outside current policy or a grant's permissions.",
        "Check the trusted scope, principal, amount and applicable rule.")
    | "operation" => some ("The invocation has a different operation digest or a malformed challenge identifier.",
        "Compare the trusted request bytes, route, content type and charge with the signed intent. Check the challenge identifier.")
    | "approval" => some ("The approval is missing, unexpected or mismatched for this invocation.",
        "Check the configured reviewer and obtain independent approval for this exact invocation when required.")
    | "challenge" => some ("The challenge is missing, expired, already used or bound to different policy or operation data.",
        "Reconcile any earlier attempt before requesting a fresh challenge for still-authorized work.")
    | "exhausted" => some ("A grant in the chain has insufficient calls or budget remaining.",
        "Stop the job and check usage and current consent with the issuer.")
    | "unavailable" => some ("A decision could not be completed or confirmed.",
        "Pause execution, check the gate and reconcile any existing reservation before retrying.")
    | _ => none
  return Json.mkObj [("reason", toJson reason), ("meaning", toJson meaning), ("nextStep", toJson nextStep)]

end AgentId.Cli
