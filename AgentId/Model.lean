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
