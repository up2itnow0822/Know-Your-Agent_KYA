import AgentId.Gate

open Lean
namespace AgentId.Example

def scope : Scope := ⟨"invoice.reserve", "invoice:42", "POST"⟩
def usd (n : Nat) : Money := ⟨"USD", n⟩
def audience := "https://invoices.example"

def operation : Operation := {
  toScope := scope, target := audience ++ "/42?revision=1", contentType := "application/json"
  body := encode "{\"invoice\":42}", charge? := some (usd 400)
}

structure Fixture where
  path : String
  issuer : Signer
  planner : Signer
  worker : Signer
  reviewer : Signer
  policy : Policy
  chain : List String

def generate (dir : System.FilePath) (name : String) : IO Signer := do
  let file := (dir / (name ++ ".key")).toString
  discard <| createKey file
  fileSigner file ("did:web:" ++ name ++ ".example")

def setup (dir : System.FilePath) : IO Fixture := do
  let issuer ← generate dir "issuer"
  let planner ← generate dir "planner"
  let worker ← generate dir "worker"
  let reviewer ← generate dir "reviewer"
  let path := (dir / "gate.sqlite").toString
  let policy : Policy := {
    tenant := "billing", audience, authority := issuer.identity.did, version := "pilot"
    rules := [{ toScope := scope, approver? := some reviewer.identity.did,
                maxCharge? := some (usd 500), principals? := some ["account-7"] }]
  }
  initializeGate path policy
  let expiry := (← now) + 3600
  for (key, role) in [(issuer,"authority"),(planner,"agent"),(worker,"agent"),(reviewer,"approver")] do
    discard <| enroll path ⟨key.identity, role, expiry⟩
  let root ← issueGrant issuer {
    holder := planner.identity, scopes := [scope], calls := 3, budget? := some (usd 700)
    depth? := some 1, ttl? := some 300, tenant := policy.tenant, audience
    principal := "account-7", mission := "order-17"
  }
  let child ← delegateGrant planner root {
    holder := worker.identity, scopes := [scope], calls := 2, budget? := some (usd 600)
  }
  return ⟨path,issuer,planner,worker,reviewer,policy,[root,child]⟩

def prepare (f : Fixture) (op := operation) : IO Presentation := do
  present f.worker f.chain (← challenge f.path op) op

def expect (d : Decision) (reason : String) : IO Unit := do
  unless d.reason == reason && d.allowed == (reason == "allow") do
    throw (IO.userError ("expected " ++ reason ++ ", got " ++ d.reason))

def run : IO Json := IO.FS.withTempDir fun dir => do
  let f ← setup dir
  let first ← prepare f
  let needsReview ← authorize f.path first operation
  expect needsReview "approval"
  let context ← review f.path first operation
  unless context.approver? == some f.reviewer.identity.did do throw (IO.userError "review context")
  let request ← approve f.reviewer first operation
  let accepted ← authorize f.path request operation
  expect accepted "allow"
  let repeated ← authorize f.path request operation
  expect repeated "challenge"
  let queued ← approve f.reviewer (← prepare f) operation
  let limit ← authorize f.path queued operation
  expect limit "exhausted"
  withdraw f.path "cancel" "order-17"
  let cancelled ← authorize f.path queued operation
  expect cancelled "withdrawn"
  let evidence ← audit f.path
  return Json.mkObj [("status","pass"),("audit",evidence),
    ("decisions",toJson [needsReview.reason,accepted.reason,repeated.reason,limit.reason,cancelled.reason])]

end AgentId.Example
