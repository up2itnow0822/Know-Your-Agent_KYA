import AgentId.Storage
import AgentId.Wire

open Lean
namespace AgentId

structure Pin where
  identity : Identity
  role : String
  expiresAt : Nat
  deriving FromJson, ToJson

structure Event where
  id : String
  seq : Nat
  atTime : Nat
  policy : String
  kind : String
  reason : String
  refs : List String
  previous : String
  deriving ToJson, FromJson

structure Receipt where
  event : Event
  hash : String
  deriving ToJson, FromJson

structure Context where
  db : Store
  policy : Policy
  time : Nat
  revision : String

def readStored [FromJson α] [ToJson α] (db : Store) (key : String) : IO (Option α) := do
  let some raw ← db.read key | return none
  let .ok obj := Json.parse raw | throw (IO.userError "unavailable")
  return some (← asIO (strict obj))

def stored [FromJson α] [ToJson α] (db : Store) (key : String) : IO α := do
  let some value ← readStored (α := α) db key | throw (IO.userError "unavailable")
  return value

def save [ToJson α] (db : Store) (key : String) (data : α) : IO Unit :=
  db.write key (toJson data).compress

def genesis := sha "webmcp-id/lean/v2/audit"

def appendEvent (c : Context) (kind reason : String) (refs : List String := []) : IO Receipt := do
  let seq := (← stored (α := Nat) c.db "count") + 1
  let e : Event := ⟨← fresh, seq, c.time, sha (toJson c.policy).compress, kind, reason,
    refs, ← stored c.db "checkpoint"⟩
  let r : Receipt := ⟨e, sha (toJson e).compress⟩
  save c.db ("event:" ++ toString seq) r
  save c.db "checkpoint" r.hash
  save c.db "count" seq
  return r

def initializeGate (path : String) (p : Policy) : IO Unit := do
  unless validPolicy p do throw (IO.userError "invalid policy")
  withLedger path true fun db => do
    let t ← now
    let revision ← fresh
    save db "version" (2 : Nat)
    save db "clock" t
    save db "policy" p
    save db "revision" revision
    save db "checkpoint" genesis
    save db "count" (0 : Nat)
    discard <| appendEvent ⟨db,p,t,revision⟩ "init" "init"

def transaction (path : String) (act : Context → IO α) : IO α :=
  withLedger path false fun db => do
    let t ← now
    let last : Nat ← stored db "clock"
    let p : Policy ← stored db "policy"
    let revision : String ← stored db "revision"
    let version : Nat ← stored db "version"
    unless version == 2 && validPolicy p && t ≥ last && hashOK revision do
      throw (IO.userError "unavailable")
    save db "clock" t
    act ⟨db, p, t, revision⟩

def updatePolicy (path : String) (p : Policy) : IO Unit :=
  transaction path fun c => do
    unless validPolicy p && p.tenant == c.policy.tenant && p.audience == c.policy.audience &&
      p.version != c.policy.version do throw (IO.userError "wrong_context")
    save c.db "policy" p
    save c.db "revision" (← fresh)
    discard <| appendEvent c "policy" "policy" [sha (toJson p).compress]

def stopped (db : Store) (kind value : String) : IO Bool := do
  return (← db.read ("stop:" ++ sha (kind ++ ":" ++ value))).isSome

def withdraw (path kind value : String) : IO Unit :=
  transaction path fun c => do
    let valid := match kind with
      | "retire" | "revoke" => hashOK value
      | "disable" => validDid value
      | "cancel" | "disablePrincipal" => shortId value
      | _ => false
    unless valid do throw (IO.userError "invalid withdrawal")
    let ref := sha (kind ++ ":" ++ value)
    c.db.write ("stop:" ++ ref) "1"
    discard <| appendEvent c kind kind [ref]

def enroll (path : String) (pin : Pin) : IO String :=
  transaction path fun c => do
    let i := pin.identity
    let kid := thumbprint i.x
    unless validDid i.did && validKey i.x && pin.expiresAt > c.time && pin.expiresAt ≤ 253402300799 &&
      ["authority","agent","approver"].contains pin.role do throw (IO.userError "invalid enrollment")
    let role ← c.db.read ("role:" ++ i.did)
    let existsPin ← c.db.read ("pin:" ++ kid)
    if existsPin.isSome || role.any (· != pin.role) || (← stopped c.db "disable" i.did) ||
      (← stopped c.db "retire" kid) then throw (IO.userError "untrusted")
    save c.db ("pin:" ++ kid) pin
    c.db.write ("role:" ++ i.did) pin.role
    discard <| appendEvent c "enroll" "enroll" [kid]
    return kid

def keyStatus (path kid : String) : IO Json :=
  transaction path fun c => do
    let p : Pin ← stored c.db ("pin:" ++ kid)
    let disabled ← stopped c.db "disable" p.identity.did
    let retired ← stopped c.db "retire" kid
    return Json.mkObj [("pin", toJson p), ("disabled", toJson disabled), ("retired", toJson retired),
      ("active", toJson (!disabled && !retired && p.expiresAt > c.time))]

def challenge (path : String) (op : Operation) : IO String :=
  transaction path fun c => do
    let h ← asIO (intent op c.policy.audience)
    c.db.prune c.time.toUInt64
    if (← c.db.pending) >= 4096 then throw (IO.userError "unavailable")
    let nonce ← fresh
    c.db.expiring ("nonce:" ++ sha nonce) (c.revision ++ h) (c.time+60).toUInt64
    return nonce

structure Checkpoint where
  count : Nat
  checkpoint : String
  deriving FromJson, ToJson

/-- Scan once in the ledger transaction. Keep accumulated results private until
the archived prefix, every receipt and the terminal head have been checked. -/
private def verifiedHistory (path : String) (expected? : Option String)
    (anchor? : Option Checkpoint) (initial : α) (step : α → Event → IO α) : IO (Checkpoint × α) :=
  transaction path fun c => do
    let count : Nat ← stored c.db "count"
    let head : String ← stored c.db "checkpoint"
    if let some anchor := anchor? then
      unless anchor.count > 0 && anchor.count ≤ count && hashOK anchor.checkpoint do
        throw (IO.userError "checkpoint outside history")
    let mut prev := genesis
    let mut result := initial
    for i in [1:count+1] do
      let r : Receipt ← stored c.db ("event:" ++ toString i)
      unless r.event.seq == i && r.event.previous == prev && sha (toJson r.event).compress == r.hash do
        throw (IO.userError "audit discontinuity")
      if anchor?.any (fun a => a.count == i && a.checkpoint != r.hash) then
        throw (IO.userError "checkpoint mismatch")
      result ← step result r.event
      prev := r.hash
    unless count > 0 && prev == head && expected?.all (· == head) do
      throw (IO.userError "checkpoint mismatch")
    return (⟨count, head⟩, result)

/-- An archived checkpoint constrains the prefix even after later commits.
A current-head comparison, when requested, is still exact. -/
def audit (path : String) (expected? : Option String := none)
    (anchor? : Option Checkpoint := none) : IO Json := do
  let (head, _) ← verifiedHistory path expected? anchor? () (fun _ _ => pure ())
  return toJson head

inductive ReservationResult where
  | matchingAllow (proofRef decisionId : String) (sequence : Nat)
  | noMatchingAllow (proofRef : String)
  deriving BEq

instance : ToJson ReservationResult where
  toJson
    | .matchingAllow ref id seq => Json.mkObj [("proofRef", toJson ref), ("status", "matching_allow"),
        ("decisionId", toJson id), ("sequence", toJson seq)]
    | .noMatchingAllow ref => Json.mkObj [("proofRef", toJson ref),
        ("status", "no_matching_allow_through_head")]

structure ReservationReport where
  head : Checkpoint
  results : Array ReservationResult
  deriving ToJson

/-- Locate allow receipts for saved invocation digests. A missing match cannot
identify a denial. Even a match says nothing about downstream execution. -/
def reservations (path : String) (anchor : Checkpoint) (proofRefs : Array String) :
    IO ReservationReport := do
  unless 0 < proofRefs.size && proofRefs.size ≤ 64 && proofRefs.all hashOK do
    throw (IO.userError "expected 1–64 proof references")
  let wanted := Std.HashSet.ofArray proofRefs
  unless wanted.size == proofRefs.size do throw (IO.userError "duplicate proof reference")
  let initial : Std.HashMap String (String × Nat) := {}
  let (head, found) ← verifiedHistory path none (some anchor) initial fun hits event => do
    if event.kind != "allow" then return hits
    let ref :: _ := event.refs | throw (IO.userError "missing allow reference")
    if !wanted.contains ref then return hits
    if hits.contains ref then throw (IO.userError "multiple allows for one proof")
    return hits.insert ref (event.id, event.seq)
  let results := proofRefs.map fun ref =>
    match found[ref]? with
    | some (id, seq) => ReservationResult.matchingAllow ref id seq
    | none => .noMatchingAllow ref
  return { head, results }

def history (path : String) (after limit : Nat) : IO (Array Receipt) :=
  transaction path fun c => do
    let count : Nat ← stored c.db "count"
    let mut entries := #[]
    for i in [after+1:min count (after + min limit 1000) + 1] do
      entries := entries.push (← stored c.db ("event:" ++ toString i))
    return entries

end AgentId
