import AgentId.Wire

open Lean
namespace AgentId

structure Request where
  id : String
  presentation : Presentation
  operation : Operation
  deriving FromJson, ToJson

def checkBatch (items : Array Request) : Except String Unit := do
  ensure (0 < items.size && items.size ≤ 64) "invalid batch size"
  let ids := items.toList.map (·.id)
  ensure (ids.all shortId && ids.eraseDups.length == ids.length) "invalid batch ids"

structure RequestReference where
  id : String
  proofRef : String
  deriving ToJson, BEq

private def referenceFor (item : Request) : Except String RequestReference :=
  match unpack Invocation item.presentation.proof with
  | .ok proof => .ok ⟨item.id, proof.ref⟩
  | .error _ => .error "invalid invocation encoding"

/-- Prepare correlation records from the same payload that will be submitted.
This parses the invocation but establishes neither authenticity nor permission.
Repeated proofs cannot identify separate reservations, even with distinct IDs. -/
def batchReferences (items : Array Request) : Except String (Array RequestReference) := do
  checkBatch items
  let records ← items.toList.mapM referenceFor
  let refs := records.map (·.proofRef)
  ensure (refs.eraseDups.length == refs.length) "repeated proof reference"
  return records.toArray

private theorem referenceIds (items : List Request) (records : List RequestReference)
    (ok : items.mapM referenceFor = .ok records) :
    records.map (·.id) = items.map (·.id) := by
  induction items generalizing records with
  | nil =>
    simp [pure, Except.pure] at ok
    subst records
    rfl
  | cons item rest ih =>
    rw [List.mapM_cons] at ok
    cases h : unpack Invocation item.presentation.proof <;>
      cases t : rest.mapM referenceFor <;>
      simp [referenceFor, h, t, bind, Except.bind, pure, Except.pure] at ok
    subst records
    simp [ih _ t]

/-- A successful extraction preserves every caller ID, including its position. -/
theorem batch_references_preserve_ids (items : Array Request) (records : Array RequestReference)
    (ok : batchReferences items = .ok records) :
    records.map (·.id) = items.map (·.id) := by
  unfold batchReferences at ok
  cases h : checkBatch items <;> cases t : items.toList.mapM referenceFor <;>
    simp [h, t, bind, Except.bind, pure, Except.pure, ensure] at ok
  split at ok <;> simp at ok
  subst records
  apply Array.toList_inj.mp
  simpa using referenceIds _ _ t

end AgentId
