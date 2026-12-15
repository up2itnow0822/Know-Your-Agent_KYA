import AgentId.Ledger
import AgentId.Issue

open Lean
namespace AgentId

structure Actor where
  authority : String
  principal : String
  mission : String
  agent : String
  keyId : String
  grantRefs : List String
  operation : String
  proofExpiresAt : Nat
  approver? : Option String
  deriving ToJson

structure Decision where
  allowed : Bool
  reason : String
  actor? : Option Actor := none
  receipt? : Option Receipt := none
  deriving ToJson

private abbrev Check := ExceptT String IO

private def need (b : Bool) (reason : String) : Check Unit := do
  unless b do throw reason

private def checkResult (e : Except String α) : Check α :=
  match e with
  | .ok a => pure a
  | .error reason => throw reason

private def live (db : Store) (kind value : String) : Check Unit := do
  if ← stopped db kind value then throw "withdrawn"

private def authenticate (c : Context) (s : Signed α) (claims : Common) (role : String) (ttl : Nat) :
    Check Unit := do
  need (claims.tenant == c.policy.tenant && claims.aud == c.policy.audience) "wrong_context"
  need (timely claims c.time ttl) "expired"
  live c.db "retire" s.kid
  live c.db "disable" claims.iss
  let some pin ← readStored (α := Pin) c.db ("pin:" ++ s.kid) | throw "untrusted"
  need (pin.role == role && pin.identity.did == claims.iss &&
    thumbprint pin.identity.x == s.kid) "untrusted"
  need (pin.expiresAt > c.time) "expired"
  need (verifySig pin.identity.x s.input s.signature) "invalid"

private def checkGrants (c : Context) (chain : List String) :
    Check (List (Signed Grant)) := do
  need (!chain.isEmpty && chain.length ≤ 4) "invalid"
  let mut links : List (Signed Grant) := []
  for token in chain do
    let s ← checkResult (unpack Grant token)
    let g := s.value
    need (validGrant g) "invalid"
    authenticate c s g.toCommon (if links.isEmpty then "authority" else "agent") 900
    match links with
    | [] => need (g.iss == c.policy.authority && g.parent?.isNone) "untrusted"
    | parent :: _ =>
      need (g.parent? == some parent.ref && s.kid == parent.value.cnf.jkt &&
        narrower g parent.value) "delegation"
    need (!links.any (fun p => p.value.cnf.jkt == g.cnf.jkt)) "delegation"
    live c.db "revoke" s.ref
    links := s :: links
  return links

private def localRule (p : Policy) (op : Operation) (principal : String) : Check Rule := do
  let some rule := p.rules.find? (fun r => r.toScope == op.toScope) | throw "policy"
  need (rule.principals?.all (·.contains principal)) "policy"
  need (rule.maxCharge?.isSome == op.charge?.isSome && below op.charge? rule.maxCharge?) "policy"
  return rule

private def checkApproval (c : Context) (req : Presentation) (rule : Rule) (proof : Invocation) :
    Check Unit := do
  match rule.approver?, req.approval? with
  | none, none => return
  | some name, some token =>
    let s ← checkResult (unpack Approval token)
    let a := s.value
    authenticate c s a.toCommon "approver" 60
    need (a.iss == name && a.operation == proof.operation && a.proof == sha req.proof &&
      a.iat ≥ proof.iat && a.exp ≤ proof.exp) "approval"
  | _, _ => throw "approval"

private structure Pending where
  actor : Actor
  challengeKey : String
  debits : List (String × Usage × Nat)

private def balance (db : Store) (cost : Nat) (link : Signed Grant) :
    Check (String × Usage × Nat) := do
  let key := "usage:" ++ link.ref
  let g := link.value
  let previous ← readStored (α := Usage) db key
  let budget := (g.budget?.map Money.minor).getD 0
  let some next := debit g.calls budget cost (previous.getD {}) | throw "exhausted"
  return (key, next, g.exp)

private def evaluate (c : Context) (req : Presentation) (op : Operation) (reviewOnly : Bool) :
    Check Pending := do
  let operation ← checkResult (intent op c.policy.audience)
  let links ← checkGrants c req.chain
  let leaf :: _ := links | throw "invalid"
  let g := leaf.value
  let s ← checkResult (unpack Invocation req.proof)
  let p := s.value
  authenticate c s p.toCommon "agent" 60
  need (s.kid == g.cnf.jkt && p.iss == g.sub && p.grant == leaf.ref &&
    p.iat ≥ g.iat && p.exp ≤ g.exp) "untrusted"
  need (p.operation == operation && hashOK p.nonce) "operation"
  let rule ← localRule c.policy op g.principal
  for link in links do
    need (link.value.scopes.contains op.toScope && below op.charge? link.value.budget?) "policy"
  let challengeKey := "nonce:" ++ sha p.nonce
  need ((← c.db.read challengeKey) == some (c.revision ++ operation)) "challenge"
  live c.db "cancel" g.mission
  live c.db "disablePrincipal" g.principal
  let debits ← links.mapM (balance c.db ((op.charge?.map Money.minor).getD 0))
  unless reviewOnly do checkApproval c req rule p
  let actor : Actor := {
    authority := c.policy.authority, principal := g.principal, mission := g.mission, agent := p.iss
    keyId := s.kid, grantRefs := links.reverse.map (·.ref), operation
    proofExpiresAt := p.exp, approver? := rule.approver?
  }
  return ⟨actor, challengeKey, debits⟩

/-- Authenticate the proposed action for the approval UI. No permission is consumed or granted. -/
def review (path : String) (req : Presentation) (op : Operation) : IO Actor :=
  transaction path fun c => do
    c.db.prune c.time.toUInt64
    let checked ← asIO (← (evaluate c req op true).run)
    return checked.actor

private def decide (c : Context) (req : Presentation) (op : Operation) : IO Decision := do
  c.db.prune c.time.toUInt64
  match ← (evaluate c req op false).run with
  | .error reason =>
    return { allowed := false, reason, receipt? := some (← appendEvent c "deny" reason) }
  | .ok pending =>
    c.db.erase pending.challengeKey
    for (key, u, expiry) in pending.debits do
      c.db.expiring key (toJson u).compress expiry.toUInt64
    let receipt ← appendEvent c "allow" "allow" (sha req.proof :: pending.actor.grantRefs)
    return { allowed := true, reason := "allow", actor? := some pending.actor, receipt? := some receipt }

/-- Return an allow only after the committing transaction has succeeded. -/
def authorize (path : String) (req : Presentation) (op : Operation) : IO Decision := do
  try transaction path (fun c => decide c req op)
  catch _ => return { allowed := false, reason := "unavailable" }

structure Request where
  id : String
  presentation : Presentation
  operation : Operation
  deriving FromJson, ToJson

structure Result where
  id : String
  decision : Decision
  deriving ToJson

/-- Validate the complete envelope before any debits. Use the single-call gate per
item so each decision gets a fresh policy, time, cancellation check and commit. -/
def authorizeBatch (path : String) (items : Array Request) : IO (Array Result) := do
  unless 0 < items.size && items.size ≤ 64 do throw (IO.userError "invalid batch size")
  let ids := items.toList.map (·.id)
  unless ids.all shortId && ids.eraseDups.length == ids.length do
    throw (IO.userError "invalid batch ids")
  items.mapM fun item => do
    let decision ← authorize path item.presentation item.operation
    return ⟨item.id, decision⟩

end AgentId
