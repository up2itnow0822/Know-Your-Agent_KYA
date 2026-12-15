import AgentId.Example

open Lean AgentId AgentId.Example

def check (ok : Bool) (detail : String) : IO Unit :=
  unless ok do throw (IO.userError detail)

def refuses (act : IO α) : IO Unit := do
  let refused ← try
    discard act
    pure false
  catch _ => pure true
  check refused "expected refusal"

def usingFixture (run : Fixture → IO Unit) : IO Unit :=
  IO.FS.withTempDir fun dir => do run (← setup dir)

def signedRequest (f : Fixture) (op := operation) := do
  approve f.reviewer (← prepare f op) op

def identityJourney (f : Fixture) : IO Unit := do
  let original := f.worker.identity
  let kid := thumbprint original.x
  check (← keyStatus f.path kid |>.map (fun j => j.getObjValD "active" == toJson true)) "active key"
  let doc ← asIO (publicDocument original)
  check (doc.getObjValD "id" == toJson original.did) "DID"
  let expiry := (← now) + 120
  let replacement ← generate (System.FilePath.mk f.path).parent.get! "replacement"
  let rotated := { replacement.identity with did := original.did }
  let next ← enroll f.path ⟨rotated, "agent", expiry⟩
  let req ← signedRequest f
  withdraw f.path "retire" kid
  expect (← authorize f.path req operation) "withdrawn"
  check ((← keyStatus f.path next).getObjValD "active" == toJson true) "rotation"
  withdraw f.path "disable" original.did
  check ((← keyStatus f.path next).getObjValD "active" == toJson false) "disabled"
  refuses (enroll f.path ⟨original, "agent", expiry⟩)
  refuses (initializeGate f.path f.policy)

def delegationJourney (f : Fixture) : IO Unit := do
  let parent := f.chain.head!
  let proposed : Terms := { holder := f.worker.identity, calls := 1, scopes := [scope] }
  refuses (delegateGrant f.planner parent { proposed with calls := 4 })
  refuses (delegateGrant f.planner parent { proposed with budget? := some (usd 900) })
  refuses (delegateGrant f.planner parent { proposed with depth? := some 1 })
  refuses (delegateGrant f.planner parent { proposed with scopes := [{ scope with resource := "other" }] })
  let req ← signedRequest f
  let actor ← review f.path req operation
  check (actor.grantRefs.length == 2 && actor.principal == "account-7") "delegation trace"
  withdraw f.path "revoke" actor.grantRefs.head!
  expect (← authorize f.path req operation) "withdrawn"

def intentJourney (f : Fixture) : IO Unit := do
  let req ← signedRequest f
  for op in [{ operation with body := encode "changed" }, { operation with target := audience ++ "/42" },
             { operation with charge? := some (usd 100) }, { operation with action := "different" }] do
    expect (← authorize f.path req op) "operation"
  let second ← prepare f
  expect (← authorize f.path { second with approval? := req.approval? } operation) "approval"
  expect (← authorize f.path req operation) "allow"
  expect (← authorize f.path req operation) "challenge"

def policyJourney (f : Fixture) : IO Unit := do
  let p := { f.policy with version := "revision" }
  let req ← signedRequest f
  updatePolicy f.path p
  expect (← authorize f.path req operation) "challenge"
  let op := { operation with charge? := some (usd 501) }
  expect (← authorize f.path (← signedRequest f op) op) "policy"
  withdraw f.path "disablePrincipal" "account-7"
  expect (← authorize f.path (← signedRequest f) operation) "withdrawn"

def race (f : Fixture) : IO Unit := do
  let requests ← (List.range 6).mapM fun _ => signedRequest f
  let tasks ← requests.mapM fun req => IO.asTask (authorize f.path req operation) .dedicated
  let decisions ← tasks.mapM fun t => do IO.ofExcept (← IO.wait t)
  check ((decisions.filter (·.allowed)).length == 1) "one allow"
  check ((decisions.filter (·.reason == "exhausted")).length == 5) "five exhausted"
  discard <| audit f.path

def siblingsJourney (f : Fixture) : IO Unit := do
  let other ← generate (System.FilePath.mk f.path).parent.get! "second"
  discard <| enroll f.path ⟨other.identity, "agent", (← now) + 120⟩
  let parent := f.chain.head!
  let child ← delegateGrant f.planner parent {
    holder := other.identity, calls := 2, scopes := [scope], budget? := some (usd 700)
  }
  let sibling := { f with chain := [parent, child], worker := other }
  let earlier ← signedRequest sibling
  expect (← authorize f.path (← signedRequest f) operation) "allow"
  expect (← authorize f.path earlier operation) "exhausted"
  let remainder := { operation with charge? := some (usd 300) }
  expect (← authorize f.path (← signedRequest sibling remainder) remainder) "allow"

def expiryJourney (f : Fixture) : IO Unit := do
  let req ← signedRequest f
  let proof ← asIO (unpack Invocation req.proof)
  check (timely proof.value.toCommon (proof.value.exp - 1) 60) "last valid second"
  check (!timely proof.value.toCommon proof.value.exp 60) "exclusive expiry"
  let grant ← issueGrant f.issuer {
    holder := f.worker.identity, calls := 1, scopes := [scope], ttl? := some 2
    budget? := some (usd 500), tenant := f.policy.tenant, audience
    principal := "account-7", mission := "expiring"
  }
  let short ← signedRequest { f with chain := [grant] }
  IO.sleep 2100
  expect (← authorize f.path short operation) "expired"
  expect (← authorize f.path req operation) "allow"

def auditJourney (f : Fixture) : IO Unit := do
  let head := (← audit f.path).getObjValD "checkpoint"
  let req ← signedRequest f
  expect (← authorize f.path req operation) "allow"
  let log ← history f.path 0 10
  let raw := (toJson log).compress
  check (!raw.contains req.proof && !raw.contains f.worker.identity.did &&
    !raw.contains operation.body) "audit minimization"
  discard <| audit f.path (some (log.back?.map Receipt.hash |>.getD ""))
  refuses (audit f.path (some (head.getStr?.toOption.getD "")))
  refuses (withLedger f.path false fun db => do
    db.erase "policy"
    throw (IO.userError "intentional rollback") : IO Unit)
  discard <| audit f.path
  expect (← authorize (f.path ++ ".absent") req operation) "unavailable"

def batchJourney (f : Fixture) : IO Unit := do
  let req ← signedRequest f
  let a : Request := ⟨"a", req, operation⟩
  let b : Request := ⟨"b", ← signedRequest f, operation⟩
  let before ← audit f.path
  refuses (authorizeBatch f.path #[])
  refuses (authorizeBatch f.path #[a, a])
  refuses (authorizeBatch f.path #[a, { b with id := "" }])
  refuses (authorizeBatch f.path (Array.replicate 65 a))
  check (before == (← audit f.path)) "invalid envelope changed state"
  let results ← authorizeBatch f.path #[a, {a with id := "repeated"}, b]
  check (results.map (·.id) == #["a", "repeated", "b"]) "out of order"
  check (results.map (·.decision.reason) == #["allow", "challenge", "exhausted"]) "batch outcomes"
  check (results.map (·.decision.allowed) == #[true, false, false]) "batch permissions"
  expect (← authorize f.path req operation) "challenge"

def continuityJourney (f : Fixture) : IO Unit := do
  let anchor : Checkpoint ← asIO (strict (← audit f.path))
  expect (← authorize f.path (← signedRequest f) operation) "allow"
  let head ← audit f.path none (some anchor)
  check (head.getObjValD "count" == toJson (anchor.count + 1)) "extension"
  refuses (audit f.path none (some { anchor with count := 0 }))
  refuses (audit f.path none (some { anchor with count := anchor.count + 2 }))
  refuses (audit f.path none (some { anchor with checkpoint := sha "other" }))
  usingFixture fun other => refuses (audit other.path none (some anchor))

def main : IO Unit := do
  check (sha "" == "47DEQpj8HBSa-_TImW-5JCeuQeRkm5NMpJWZG3hSuFU") "SHA-256 vector"
  -- Ed25519 test 1, RFC 8032 section 7.1. Only the public key and signature are needed.
  let vk := "11qYAYKxCrfVS_7TyWQHOg7hcvPapiMlrwIaaPcHURo"
  let sig := "5VZDAMNgrHKQhuLMgG6CioSHfx645dl02HPgZSJJAVVfuIIVkKM7rMYeOXAc-bRr0lv18FlbviRlUUFDjnoQCw"
  check (verifySig vk "" sig) "RFC 8032"
  let digest ← asIO (intent { operation with action := "reserve" } audience)
  check (digest == "azAkN2dzq_eLytwqTAFGt8R8clFbfW9GLXcr_-M8G_A") "profile vector"
  check (decode (encode "héllo") == some "héllo" && (decode "YQ==").isNone) "base64url"
  IO.println "PASS known answers for Ed25519, SHA-256, base64url and the profile operation"
  let journeys := [("enrollment", identityJourney), ("delegation", delegationJourney),
    ("intent and approval", intentJourney), ("policy", policyJourney),
    ("shared parent allowance", siblingsJourney), ("expiry", expiryJourney),
    ("six independent transactions", race), ("audit and recovery", auditJourney),
    ("batch boundaries and order", batchJourney), ("archived checkpoint continuity", continuityJourney)]
  for (name, run) in journeys do
    usingFixture run
    IO.println ("PASS " ++ name)
  IO.println (← Example.run).compress
