import Lean.Data.Json
import Std.Tactic
open Lean

namespace AgentId

structure Identity where
  did : String
  x : String
  deriving FromJson, ToJson

structure Scope where
  action : String
  resource : String
  method : String
  deriving DecidableEq, FromJson, ToJson

structure Money where
  currency : String
  minor : Nat
  deriving FromJson, ToJson, BEq

structure Rule extends Scope where
  approver? : Option String := none
  maxCharge? : Option Money := none
  principals? : Option (List String) := none
  deriving FromJson, ToJson

structure Policy where
  tenant : String
  audience : String
  authority : String
  version : String
  rules : List Rule
  deriving FromJson, ToJson

structure Operation extends Scope where
  target : String
  contentType : String
  /-- Canonical unpadded base64url of the actual request bytes. -/
  body : String
  charge? : Option Money := none
  deriving FromJson, ToJson

structure Header where
  alg : String := "Ed25519"
  typ : String
  kid : String
  deriving FromJson, ToJson

structure Common where
  iss : String
  aud : String
  tenant : String
  iat : Nat
  exp : Nat
  jti : String
  deriving FromJson, ToJson

structure Confirmation where
  jkt : String
  deriving FromJson, ToJson

structure Grant extends Common where
  sub : String
  cnf : Confirmation
  principal : String
  mission : String
  scopes : List Scope
  calls : Nat
  budget? : Option Money := none
  depth : Nat := 0
  parent? : Option String := none
  deriving FromJson, ToJson

structure Invocation extends Common where
  grant : String
  operation : String
  nonce : String
  deriving FromJson, ToJson

structure Approval extends Common where
  proof : String
  operation : String
  deriving FromJson, ToJson

structure Presentation where
  chain : List String
  proof : String
  approval? : Option String := none
  deriving FromJson, ToJson

structure Usage where
  calls : Nat := 0
  spent : Nat := 0
  deriving FromJson, ToJson, BEq

structure Capacity where
  callsRemaining : Nat
  callsShortfall : Nat
  minorRemaining : Nat
  minorShortfall : Nat
  deriving BEq, Repr

structure GrantFunds where
  currency : String
  remainingMinor : Nat
  deriving BEq, ToJson

structure GrantCounter where
  grantRef : String
  holder : String
  holderKeyId : String
  expiresAt : Nat
  callsRemaining : Nat
  budget? : Option GrantFunds
  deriving BEq, ToJson

structure PathStop where
  kind : String
  value : String
  fromGrant : String
  deriving BEq, ToJson

/-- Administrative observation of one submitted path. Never an authorization decision. -/
structure GrantReport where
  observedAt : Nat
  authority : String
  authorityKeyId : String
  principal : String
  mission : String
  grants : List GrantCounter
  stops : List PathStop
  deriving BEq, ToJson

/-- Remaining capacity before a debit and the shortfalls for that debit. -/
def capacity (limit budget amount : Nat) (u : Usage) : Capacity where
  callsRemaining := limit - u.calls
  callsShortfall := u.calls + 1 - limit
  minorRemaining := budget - u.spent
  minorShortfall := u.spent + amount - budget

def below (child parent : Option Money) : Bool :=
  match child, parent with
  | none, _ => true
  | some a, some b => a.currency == b.currency && a.minor <= b.minor
  | some _, none => false

def narrower (child parent : Grant) : Bool :=
  child.iss == parent.sub && child.tenant == parent.tenant && child.aud == parent.aud &&
  child.principal == parent.principal && child.mission == parent.mission &&
  child.iat >= parent.iat && child.exp <= parent.exp &&
  child.depth < parent.depth && child.calls <= parent.calls &&
  child.scopes.all (fun s => parent.scopes.contains s) &&
  below child.budget? parent.budget?

/-- Pure transition used by the verifier for every member of the chain. -/
def debit (limit budget amount : Nat) (u : Usage) : Option Usage :=
  if u.calls < limit ∧ u.spent + amount ≤ budget then
    some ⟨u.calls + 1, u.spent + amount⟩
  else none

theorem remaining_accounts_for_usage {limit budget : Nat} {u : Usage}
    (calls : u.calls ≤ limit) (funds : u.spent ≤ budget) :
    (capacity limit budget 0 u).callsRemaining + u.calls = limit ∧
    (capacity limit budget 0 u).minorRemaining + u.spent = budget :=
  ⟨Nat.sub_add_cancel calls, Nat.sub_add_cancel funds⟩

theorem capacity_matches_debit (limit budget amount : Nat) (u : Usage) :
    (capacity limit budget amount u).callsShortfall = 0 ∧
      (capacity limit budget amount u).minorShortfall = 0 ↔
    (debit limit budget amount u).isSome = true := by
  change u.calls + 1 - limit = 0 ∧ u.spent + amount - budget = 0 ↔ _
  rw [Nat.sub_eq_zero_iff_le, Nat.sub_eq_zero_iff_le, Nat.succ_le_iff]
  by_cases within : u.calls < limit ∧ u.spent + amount ≤ budget
  · simp [debit, within]
  · simp [debit, within]

theorem debit_preserves_limits {cap budget amount : Nat} {before after : Usage}
    (accepted : debit cap budget amount before = some after) :
    after.calls ≤ cap ∧ after.spent ≤ budget ∧
      after.calls = before.calls + 1 ∧ after.spent = before.spent + amount := by
  unfold debit at accepted
  split at accepted
  · simp at accepted
    subst after
    rename_i h
    exact ⟨h.1, h.2, rfl, rfl⟩
  · contradiction

theorem debit_consumes_remaining {limit budget amount : Nat} {before after : Usage}
    (accepted : debit limit budget amount before = some after) :
    (capacity limit budget amount after).callsRemaining + 1 =
        (capacity limit budget amount before).callsRemaining ∧
      (capacity limit budget amount after).minorRemaining + amount =
        (capacity limit budget amount before).minorRemaining := by
  obtain ⟨callsWithin, spentWithin, callsIncrement, spentIncrement⟩ :=
    debit_preserves_limits accepted
  rw [callsIncrement] at callsWithin
  rw [spentIncrement] at spentWithin
  simp only [capacity, callsIncrement, spentIncrement, ← Nat.sub_sub]
  exact ⟨Nat.sub_add_cancel (Nat.le_sub_of_add_le' callsWithin),
    Nat.sub_add_cancel (Nat.le_sub_of_add_le' spentWithin)⟩

theorem last_call_consumes_allowance {cap budget amount : Nat} {u next : Usage}
    (last : u.calls + 1 = cap) (ok : debit cap budget amount u = some next) :
    ∀ further, debit cap budget further next = none := by
  intro further
  have h := (debit_preserves_limits ok).2.2.1
  simp [debit, h, last]

theorem handoff_limits {child parent : Grant} (ok : narrower child parent = true) :
    child.calls ≤ parent.calls ∧ child.depth < parent.depth ∧
    child.exp ≤ parent.exp ∧ parent.iat ≤ child.iat := by
  simp only [narrower, Bool.and_eq_true, decide_eq_true_eq] at ok
  obtain ⟨⟨⟨⟨⟨⟨_, h1⟩, h2⟩, h3⟩, h4⟩, _⟩, _⟩ := ok
  exact ⟨h4, h3, h2, h1⟩

theorem no_extra_permission {child parent : Grant} (ok : narrower child parent = true)
    (s : Scope) (member : s ∈ child.scopes) : s ∈ parent.scopes := by
  have h := (Bool.and_eq_true _ _).mp ok
  have hall := ((Bool.and_eq_true _ _).mp h.1).2
  have m := List.all_eq_true.mp hall s member
  exact List.contains_iff_mem.mp m

theorem handoff_preserves_context {child parent : Grant} (ok : narrower child parent = true) :
    child.iss = parent.sub ∧ child.tenant = parent.tenant ∧ child.aud = parent.aud ∧
    child.principal = parent.principal ∧ child.mission = parent.mission := by
  simp only [narrower, Bool.and_eq_true, beq_iff_eq] at ok
  obtain ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨h1,h2⟩,h3⟩,h4⟩,h5⟩,_⟩,_⟩,_⟩,_⟩,_⟩,_⟩ := ok
  exact ⟨h1,h2,h3,h4,h5⟩

theorem no_extra_budget {child parent : Grant} {amount : Money}
    (ok : narrower child parent = true) (priced : child.budget? = some amount) :
    ∃ limit, parent.budget? = some limit ∧
      amount.currency = limit.currency ∧ amount.minor ≤ limit.minor := by
  have h := ((Bool.and_eq_true _ _).mp ok).2
  cases he : parent.budget? with
  | none => simp [priced, he, below] at h
  | some limit =>
    refine ⟨limit, rfl, ?_⟩
    simpa [priced, he, below] using h

end AgentId
