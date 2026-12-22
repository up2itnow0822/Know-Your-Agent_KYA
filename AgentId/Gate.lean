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

private def checkWindow (c : Context) (claims : Common) (ttl : Nat) : Check Unit := do
  need (claims.tenant == c.policy.tenant && claims.aud == c.policy.audience) "wrong_context"
  need (timely claims c.time ttl) "expired"

private def enrolledKey (c : Context) (kid did role : String) : Check String := do
  let some pin ← readStored (α := Pin) c.db ("pin:" ++ kid) | throw "untrusted"
  need (pin.role == role && pin.identity.did == did &&
    thumbprint pin.identity.x == kid) "untrusted"
  need (pin.expiresAt > c.time) "expired"
  return pin.identity.x

private def checkSigner (c : Context) (s : Signed α) (did role : String) : Check Unit := do
  let key ← enrolledKey c s.kid did role
  need (verifySig key s.input s.signature) "invalid"

private def authenticate (c : Context) (s : Signed α) (claims : Common) (role : String) (ttl : Nat) :
    Check Unit := do
  checkWindow c claims ttl
  live c.db "retire" s.kid
  live c.db "disable" claims.iss
  checkSigner c s claims.iss role

private def parseGrant (token : String) : Check (Signed Grant) := do
  let s ← checkResult (unpack Grant token)
  need (validGrant s.value) "invalid"
  return s

private def checkLink (c : Context) (links : List (Signed Grant)) (s : Signed Grant) :
    Check Unit := do
  let g := s.value
  match links with
  | [] => need (g.iss == c.policy.authority && g.parent?.isNone) "untrusted"
  | parent :: _ =>
    need (g.parent? == some parent.ref && s.kid == parent.value.cnf.jkt &&
      narrower g parent.value) "delegation"
  need (!links.any (fun p => p.value.cnf.jkt == g.cnf.jkt)) "delegation"

private def checkGrants (c : Context) (chain : List String) :
    Check (List (Signed Grant)) := do
  need (!chain.isEmpty && chain.length ≤ 4) "invalid"
  let mut links : List (Signed Grant) := []
  for token in chain do
    let s ← parseGrant token
    authenticate c s s.value.toCommon (if links.isEmpty then "authority" else "agent") 900
    checkLink c links s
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

structure BudgetBalance where
  currency : String
  remainingMinor : Nat
  shortfallMinor : Nat
  deriving ToJson, BEq

structure GrantBalance where
  grantRef : String
  holder : String
  callsRemaining : Nat
  callsShortfall : Nat
  budget? : Option BudgetBalance
  deriving ToJson, BEq

structure Preview where
  observedAt : Nat
  proofRef : String
  actor : Actor
  balances : List GrantBalance
  deriving ToJson

private structure Proposal where
  actor : Actor
  challengeKey : String
  links : List (Signed Grant)
  cost : Nat
  rule : Rule
  proof : Invocation

/-- Establish eligibility before any quota information is returned. -/
private def proposal (c : Context) (req : Presentation) (op : Operation) : Check Proposal := do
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
  let actor : Actor := {
    authority := c.policy.authority, principal := g.principal, mission := g.mission, agent := p.iss
    keyId := s.kid, grantRefs := links.reverse.map (·.ref), operation
    proofExpiresAt := p.exp, approver? := rule.approver?
  }
  return ⟨actor, challengeKey, links, (op.charge?.map Money.minor).getD 0, rule, p⟩

private def account (db : Store) (link : Signed Grant) : IO (String × Usage × Nat) := do
  let key := "usage:" ++ link.ref
  let previous ← readStored (α := Usage) db key
  return (key, previous.getD {}, (link.value.budget?.map Money.minor).getD 0)

private def currentCapacity (db : Store) (cost : Nat) (link : Signed Grant) : IO Capacity := do
  let (_, used, budget) ← account db link
  let g := link.value
  -- A saturated subtraction must not conceal inconsistent stored usage.
  unless used.calls ≤ g.calls && used.spent ≤ budget do throw (IO.userError "unavailable")
  return capacity g.calls budget cost used

private def remaining (db : Store) (cost : Nat) (link : Signed Grant) : IO GrantBalance := do
  let cap ← currentCapacity db cost link
  let g := link.value
  let money := g.budget?.map fun b =>
    BudgetBalance.mk b.currency cap.minorRemaining cap.minorShortfall
  return ⟨link.ref, g.sub, cap.callsRemaining, cap.callsShortfall, money⟩

/-- Observe a single proposal's shared limits. No approval, reservation or permission is issued. -/
def preview (path : String) (req : Presentation) (op : Operation) : IO Preview := do
  if req.approval?.isSome then throw (IO.userError "approval")
  transaction path fun c => do
    c.db.prune c.time.toUInt64
    let checked ← asIO (← (proposal c req op).run)
    let balances ← checked.links.reverse.mapM (remaining c.db checked.cost)
    return ⟨c.time, sha req.proof, checked.actor, balances⟩

-- Operators can inspect a stopped path while its signatures and pins are current.
-- Authorization always uses checkGrants and authenticate, which reject stops.
private def recordedPath (c : Context) (chain : List String) : Check (List (Signed Grant)) := do
  need (!chain.isEmpty && chain.length ≤ 4) "invalid"
  let mut links := []
  for token in chain do
    let s ← parseGrant token
    checkWindow c s.value.toCommon 900
    checkSigner c s s.value.iss (if links.isEmpty then "authority" else "agent")
    checkLink c links s
    links := s :: links
  -- Each intermediate holder signed the next link. Check the terminal pin separately.
  let leaf :: _ := links | throw "invalid"
  discard <| enrolledKey c leaf.value.cnf.jkt leaf.value.sub "agent"
  return links.reverse

private def counter (db : Store) (link : Signed Grant) : IO GrantCounter := do
  let cap ← currentCapacity db 0 link
  let g := link.value
  let money := g.budget?.map fun b => GrantFunds.mk b.currency cap.minorRemaining
  return ⟨link.ref, g.sub, g.cnf.jkt, g.exp, cap.callsRemaining, money⟩

private def pathStops (db : Store) (root : Signed Grant) (links : List (Signed Grant)) :
    IO (List PathStop) := do
  let targets : List PathStop := [
    ⟨"retire", root.kid, root.ref⟩, ⟨"disable", root.value.iss, root.ref⟩,
    ⟨"cancel", root.value.mission, root.ref⟩, ⟨"disablePrincipal", root.value.principal, root.ref⟩]
  let holders : List PathStop := links.flatMap fun s =>
    [⟨"revoke", s.ref, s.ref⟩, ⟨"retire", s.value.cnf.jkt, s.ref⟩, ⟨"disable", s.value.sub, s.ref⟩]
  let mut hits : List PathStop := []
  for t in targets ++ holders do
    if !(hits.any (fun h => h.kind == t.kind && h.value == t.value)) &&
        (← stopped db t.kind t.value) then
      hits := t :: hits
  return hits.reverse

/-- Observe one supplied path in the local administration boundary. The response
has neither an authorization nor a claim to cover other paths or issuances. -/
def inspectGrants (path : String) (chain : List String) : IO GrantReport :=
  transaction path fun c => do
    let links ← asIO (← (recordedPath c chain).run)
    let root :: _ := links | throw (IO.userError "invalid")
    let counters ← links.mapM (counter c.db)
    let stops ← pathStops c.db root links
    return ⟨c.time, root.value.iss, root.kid, root.value.principal, root.value.mission,
      counters, stops⟩

private structure Pending where
  actor : Actor
  challengeKey : String
  debits : List (String × Usage × Nat)

private def evaluate (c : Context) (req : Presentation) (op : Operation) (reviewOnly : Bool) :
    Check Pending := do
  let checked ← proposal c req op
  let debits ← checked.links.mapM fun link => do
    let (key, used, budget) ← account c.db link
    let some next := debit link.value.calls budget checked.cost used | throw "exhausted"
    return (key, next, link.value.exp)
  unless reviewOnly do checkApproval c req checked.rule checked.proof
  return ⟨checked.actor, checked.challengeKey, debits⟩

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
