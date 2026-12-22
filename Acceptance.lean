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

def previewBalancesJourney (f : Fixture) : IO Unit := do
  let other ← generate (System.FilePath.mk f.path).parent.get! "second"
  discard <| enroll f.path ⟨other.identity, "agent", (← now) + 120⟩
  let parent := f.chain.head!
  let child ← delegateGrant f.planner parent {
    holder := other.identity, calls := 1, scopes := [scope], budget? := some (usd 700)
  }
  let sibling := { f with chain := [parent, child], worker := other }
  let root : GrantBalance := ⟨sha parent, f.planner.identity.did, 3, 0, some ⟨"USD", 700, 0⟩⟩
  let worker : GrantBalance := ⟨sha f.chain.getLast!, f.worker.identity.did, 2, 0, some ⟨"USD", 600, 0⟩⟩
  let second : GrantBalance := ⟨sha child, other.identity.did, 1, 0, some ⟨"USD", 700, 0⟩⟩
  let first ← prepare f
  let queued ← prepare sibling
  let head ← audit f.path
  let before ← now
  let initial ← preview f.path first operation
  let after ← now
  check (initial.proofRef == sha first.proof) "exact preview proof"
  check (before ≤ initial.observedAt && initial.observedAt ≤ after) "preview observation time"
  check (initial.actor.grantRefs == [root.grantRef, worker.grantRef] &&
    initial.actor.agent == f.worker.identity.did &&
    initial.actor.approver? == some f.reviewer.identity.did) "preview actor"
  check (initial.balances == [root, worker]) "initial root and worker balances in order"
  check ((← preview f.path first operation).balances == initial.balances) "repeat preview debited usage"
  check ((← preview f.path queued operation).balances == [root, second]) "initial sibling balances"
  check (head == (← audit f.path)) "preview wrote an audit event"
  expect (← authorize f.path first operation) "approval"
  expect (← authorize f.path (← approve f.reviewer first operation) operation) "allow"
  expect (← authorize f.path (← approve f.reviewer queued operation) operation) "exhausted"

  refuses (review f.path queued operation)
  let siblingShort ← preview f.path queued operation
  let rootAfter := { root with callsRemaining := 2, budget? := some ⟨"USD", 300, 0⟩ }
  check (siblingShort.balances == [{ rootAfter with budget? := some ⟨"USD", 300, 100⟩ }, second])
    "only the root is short one dollar for the sibling's four-dollar request"
  let remainder := { operation with charge? := some (usd 300) }
  let workerShort ← preview f.path (← prepare f remainder) remainder
  let workerAfter := { worker with callsRemaining := 1, budget? := some ⟨"USD", 200, 100⟩ }
  check (workerShort.balances == [rootAfter, workerAfter])
    "only the first worker is short one dollar for a three-dollar request"
  let exact ← prepare sibling remainder
  check ((← preview f.path exact remainder).balances == [rootAfter, second]) "exact root balance covers charge"
  expect (← authorize f.path (← approve f.reviewer exact remainder) remainder) "allow"
  let exhausted ← preview f.path queued operation
  let rootEmpty := { root with callsRemaining := 1, budget? := some ⟨"USD", 0, 400⟩ }
  let secondSpent := { second with callsRemaining := 0, callsShortfall := 1, budget? := some ⟨"USD", 400, 0⟩ }
  check (exhausted.balances == [rootEmpty, secondSpent]) "funded zero and exhausted sibling call"

def previewValidationJourney (f : Fixture) : IO Unit := do
  let overCap := { operation with charge? := some (usd 501) }
  let abovePolicy ← prepare f overCap
  refuses (preview f.path abovePolicy overCap)
  expect (← authorize f.path abovePolicy overCap) "policy"
  let op := { operation with charge? := none }
  updatePolicy f.path { f.policy with version := "unpriced", rules :=
    [{ toScope := scope, approver? := some f.reviewer.identity.did }] }
  let grant ← issueGrant f.issuer {
    holder := f.worker.identity, calls := 2, scopes := [scope], tenant := f.policy.tenant, audience
    principal := "account-7", mission := "unpriced"
  }
  let unpriced := { f with chain := [grant] }
  let req ← prepare unpriced op
  let inspected ← preview f.path req op
  check (inspected.balances == [⟨sha grant, f.worker.identity.did, 2, 0, none⟩]) "absent unpriced budget"
  let approved ← approve f.reviewer req op
  refuses (preview f.path approved op)
  refuses (preview f.path req { op with body := encode "changed" })
  expect (← authorize f.path approved op) "allow"
  refuses (preview f.path req op)
  let pending ← prepare unpriced op
  discard <| preview f.path pending op
  withdraw f.path "revoke" (sha grant)
  refuses (preview f.path pending op)

def inspectionBalancesJourney (f : Fixture) : IO Unit := do
  let [parent, child] := f.chain | throw (IO.userError "expected a delegated chain")
  let root ← asIO (unpack Grant parent)
  let leaf ← asIO (unpack Grant child)
  let planner : GrantCounter := {
    grantRef := sha parent, holder := f.planner.identity.did, holderKeyId := thumbprint f.planner.identity.x
    expiresAt := root.value.exp, callsRemaining := 3, budget? := some ⟨"USD", 700⟩
  }
  let worker : GrantCounter := {
    grantRef := sha child, holder := f.worker.identity.did, holderKeyId := thumbprint f.worker.identity.x
    expiresAt := leaf.value.exp, callsRemaining := 2, budget? := some ⟨"USD", 600⟩
  }
  let pending ← signedRequest f
  let auditBefore ← audit f.path
  let before ← now
  let initial ← inspectGrants f.path f.chain
  let after ← now
  check (before ≤ initial.observedAt && initial.observedAt ≤ after) "inspection observation time"
  check (initial.authority == f.issuer.identity.did &&
    initial.authorityKeyId == thumbprint f.issuer.identity.x &&
    initial.principal == "account-7" && initial.mission == "order-17") "inspection grant context"
  check (initial.grants == [planner, worker] && initial.stops.isEmpty) "submitted chain in order"
  check ((← inspectGrants f.path f.chain).grants == initial.grants) "repeat inspection debited usage"
  check ((← audit f.path) == auditBefore) "inspection changed audit history"
  expect (← authorize f.path pending operation) "allow"
  let remainder := { operation with charge? := some (usd 200) }
  expect (← authorize f.path (← signedRequest f remainder) remainder) "allow"
  let exhausted ← inspectGrants f.path f.chain
  check (exhausted.grants == [
    { planner with callsRemaining := 1, budget? := some ⟨"USD", 100⟩ },
    { worker with callsRemaining := 0, budget? := some ⟨"USD", 0⟩ }]) "funded zero after spending"

  let unfunded ← issueGrant f.issuer {
    holder := f.worker.identity, calls := 1, scopes := [{ scope with resource := "unlisted" }]
    tenant := f.policy.tenant, audience, principal := "account-8", mission := "unfunded"
  }
  let unfundedGrant ← asIO (unpack Grant unfunded)
  let independent ← inspectGrants f.path [unfunded]
  check (independent.grants == [
    { worker with grantRef := sha unfunded, expiresAt := unfundedGrant.value.exp,
                  callsRemaining := 1, budget? := none }]) "unfunded grant outside local operation rules"

def inspectionStopsJourney (f : Fixture) : IO Unit := do
  let [parent, child] := f.chain | throw (IO.userError "expected a delegated chain")
  let root ← asIO (unpack Grant parent)
  let leaf ← asIO (unpack Grant child)
  let baseline ← inspectGrants f.path f.chain
  let pending ← signedRequest f
  let retirement : PathStop := ⟨"retire", thumbprint f.planner.identity.x, sha parent⟩
  withdraw f.path retirement.kind retirement.value
  let stopped ← inspectGrants f.path f.chain
  check (stopped.grants == baseline.grants && stopped.stops == [retirement]) "retired ancestor and intact counters"
  expect (← authorize f.path pending operation) "withdrawn"

  let wrongTenant ← signToken f.issuer { root.value with tenant := "another-tenant" }
  let wrongAudience ← signToken f.issuer { root.value with aud := "https://another.example" }
  refuses (inspectGrants f.path [wrongTenant])
  refuses (inspectGrants f.path [wrongAudience])
  let wrongParent ← signToken f.planner { leaf.value with parent? := some (sha "another parent") }
  refuses (inspectGrants f.path [parent, wrongParent])
  let unrelatedSignature ← f.planner.signMessage root.input
  refuses (inspectGrants f.path [parent, leaf.input ++ "." ++ unrelatedSignature])

  let other ← generate (System.FilePath.mk f.path).parent.get! "unenrolled"
  let terms : Terms := { holder := other.identity, calls := 1, scopes := [scope] }
  let unpinned ← delegateGrant f.planner parent terms
  refuses (inspectGrants f.path [parent, unpinned])
  let wrongRole ← delegateGrant f.planner parent { terms with holder := f.reviewer.identity }
  refuses (inspectGrants f.path [parent, wrongRole])
  discard <| enroll f.path ⟨other.identity, "agent", (← now) + 120⟩
  check ((← inspectGrants f.path [parent, unpinned]).stops == [retirement]) "enrolled terminal on stopped path"
  let unrelated ← issueGrant f.issuer {
    toTerms := terms, tenant := f.policy.tenant, audience, principal := "account-8", mission := "order-18"
  }
  let localStops : List PathStop := [
    ⟨"disable", f.worker.identity.did, sha child⟩, ⟨"cancel", "order-17", sha parent⟩,
    ⟨"disablePrincipal", "account-7", sha parent⟩, ⟨"revoke", sha parent, sha parent⟩,
    ⟨"revoke", sha child, sha child⟩]
  for stop in localStops do withdraw f.path stop.kind stop.value
  check ((← inspectGrants f.path [unrelated]).stops.isEmpty) "withdrawals scoped to the submitted path"
  let issuerStop : PathStop := ⟨"disable", f.issuer.identity.did, sha parent⟩
  withdraw f.path issuerStop.kind issuerStop.value
  let auditBefore ← audit f.path
  let report ← inspectGrants f.path f.chain
  let expected := retirement :: issuerStop :: localStops
  check (report.stops.length == expected.length && expected.all report.stops.contains &&
    report.grants == baseline.grants) "all verified withdrawals identify the first affected grant"
  check ((← audit f.path) == auditBefore) "stopped inspection changed audit history"

def replacementJourney (f : Fixture) : IO Unit := do
  let [parent, _] := f.chain | throw (IO.userError "expected a delegated chain")
  let dir := (System.FilePath.mk f.path).parent.get!
  let sibling ← generate dir "sibling"
  let freshWorker ← generate dir "replacement"
  let replacement := { freshWorker with identity := { freshWorker.identity with did := f.worker.identity.did } }
  let expiry := (← now) + 120
  discard <| enroll f.path ⟨sibling.identity, "agent", expiry⟩
  let siblingGrant ← delegateGrant f.planner parent {
    holder := sibling.identity, calls := 2, scopes := [scope], budget? := some (usd 500) }
  let second := { f with worker := sibling, chain := [parent, siblingGrant] }
  expect (← authorize f.path (← signedRequest f) operation) "allow"
  let two := { operation with charge? := some (usd 200) }
  expect (← authorize f.path (← signedRequest second two) two) "allow"
  let kid ← enroll f.path ⟨replacement.identity, "agent", expiry⟩
  withdraw f.path "retire" (thumbprint f.worker.identity.x)
  let [rootBefore, old] := (← inspectGrants f.path f.chain).grants
    | throw (IO.userError "missing retiring path")
  check (rootBefore.budget? == some ⟨"USD", 100⟩ && old.callsRemaining == 1 &&
    old.budget? == some ⟨"USD", 200⟩) "reconciled counters at retirement"
  let child ← delegateGrant f.planner parent {
    holder := replacement.identity, calls := 1, scopes := [scope], budget? := some (usd 100) }
  let next := { f with worker := replacement, chain := [parent, child] }
  let one := { operation with charge? := some (usd 100) }
  let req ← signedRequest next one
  let prior : Checkpoint ← asIO (strict (← audit f.path))
  let result ← authorize f.path req one
  expect result "allow"
  check (result.actor?.any (fun a => a.keyId == kid && a.grantRefs == [sha parent, sha child]))
    "replacement actor and surviving grant"
  let #[receipt] ← history f.path prior.count 2
    | throw (IO.userError "expected exactly one replacement receipt")
  check (receipt.event.kind == "allow" && receipt.event.reason == "allow" &&
    receipt.event.refs == [sha req.proof, sha parent, sha child] &&
    result.receipt?.any (fun r => toJson r == toJson receipt)) "persisted replacement allow"
  let latest : Checkpoint ← asIO (strict (← audit f.path none (some prior)))
  check (latest.count == prior.count + 1 && latest.checkpoint == receipt.hash)
    "replacement receipt extends the prior head"
  let [rootAfter, fresh] := (← inspectGrants f.path next.chain).grants
    | throw (IO.userError "missing replacement path")
  check (rootAfter.callsRemaining == 0 && rootAfter.budget? == some ⟨"USD", 0⟩ &&
    fresh.callsRemaining == 0 && fresh.budget? == some ⟨"USD", 0⟩) "replacement consumed final capacity"
  check ((← inspectGrants f.path f.chain).grants == [rootAfter, old]) "retired leaf changed"
  let cent := { operation with charge? := some (usd 1) }
  expect (← authorize f.path (← signedRequest second cent) cent) "exhausted"

def expiryJourney (f : Fixture) : IO Unit := do
  let req ← signedRequest f
  let proof ← asIO (unpack Invocation req.proof)
  check (timely proof.value.toCommon (proof.value.exp - 1) 60) "last valid second"
  check (!timely proof.value.toCommon proof.value.exp 60) "exclusive expiry"
  let transient ← generate (System.FilePath.mk f.path).parent.get! "transient"
  let pinned ← issueGrant f.issuer {
    holder := transient.identity, calls := 1, scopes := [scope], tenant := f.policy.tenant,
    audience, principal := "account-7", mission := "expiring-pin"
  }
  let grant ← issueGrant f.issuer {
    holder := f.worker.identity, calls := 1, scopes := [scope], ttl? := some 2
    budget? := some (usd 500), tenant := f.policy.tenant, audience
    principal := "account-7", mission := "expiring"
  }
  let expiresAt := (← asIO (unpack Grant grant)).value.exp
  discard <| enroll f.path ⟨transient.identity, "agent", expiresAt⟩
  discard <| inspectGrants f.path [pinned]
  discard <| inspectGrants f.path [grant]
  let shortLived := { f with chain := [grant] }
  let short ← signedRequest shortLived
  expect (← authorize f.path (← signedRequest shortLived) operation) "allow"
  let hasUsage := withLedger f.path false fun db => do
    return (← db.read ("usage:" ++ sha grant)).isSome
  check (← hasUsage) "short grant usage was not recorded"
  let before ← audit f.path
  IO.sleep 2100
  discard <| preview f.path { req with approval? := none } operation
  check (!(← hasUsage)) "preview left expired grant usage behind"
  check (before == (← audit f.path)) "expiry cleanup changed history"
  refuses (inspectGrants f.path [grant])
  refuses (inspectGrants f.path [pinned])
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

def reservationJourney (f : Fixture) : IO Unit := do
  let anchor : Checkpoint ← asIO (strict (← audit f.path))
  let req ← signedRequest f
  let proofRef := sha req.proof
  let other ← signedRequest f
  let missing := sha other.proof
  let before ← reservations f.path anchor #[proofRef]
  check (before.results == #[.noMatchingAllow proofRef]) "lookup changed pending work"
  let allowed ← authorize f.path req operation
  expect allowed "allow"
  let some receipt := allowed.receipt? | throw (IO.userError "missing receipt")
  let later : Checkpoint ← asIO (strict (← audit f.path))
  expect (← authorize f.path req operation) "challenge"
  expect (← authorize f.path other operation) "exhausted"
  let head ← audit f.path
  let expected : Array ReservationResult := #[.noMatchingAllow missing,
    .matchingAllow proofRef receipt.event.id receipt.event.seq]
  for checkpoint in [anchor, later] do
    let report ← reservations f.path checkpoint #[missing, proofRef]
    check (report.results == expected && toJson report.head == head) "history match or order"
  let refs := (Array.range 63).map (fun i => sha (toString i)) |>.push proofRef
  let full ← reservations f.path later refs
  check (full.results.size == 64 && full.results.back? == expected.back?) "64 lookups"
  for invalid in [#[], #[proofRef, proofRef], #[proofRef, "bad"], refs.push missing] do
    refuses (reservations f.path anchor invalid)
  refuses (reservations f.path { later with checkpoint := sha "other" } #[proofRef])
  check ((← audit f.path) == head) "lookup appended events"
  -- A match at an earlier sequence is unusable if the terminal check then fails.
  transaction f.path fun c => save c.db "checkpoint" anchor.checkpoint
  refuses (reservations f.path anchor #[proofRef])
  transaction f.path fun c => save c.db "checkpoint" (head.getObjValD "checkpoint")
  check ((← audit f.path) == head) "restored terminal checkpoint"
  -- A synthetic second allow must suspend reconciliation instead of picking a winner.
  transaction f.path fun c => discard (appendEvent c "allow" "allow" receipt.event.refs)
  refuses (reservations f.path anchor #[missing, proofRef])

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

def batchReferencesJourney (f : Fixture) : IO Unit := do
  let proposal ← prepare f
  let first : Request := ⟨"first", ← approve f.reviewer proposal operation, operation⟩
  let remainder := { operation with charge? := some (usd 200) }
  let second : Request := ⟨"second", ← signedRequest f remainder, remainder⟩
  let anchor : Checkpoint ← asIO (strict (← audit f.path))
  let limits := (← inspectGrants f.path f.chain).grants

  let firstRef := sha proposal.proof
  let secondRef := sha second.presentation.proof
  let expectedFirst : Array RequestReference := #[⟨first.id, firstRef⟩]
  let beforeApproval ← asIO (batchReferences #[{ first with presentation := proposal }])
  let afterApproval ← asIO (batchReferences #[first])
  check (beforeApproval == expectedFirst && afterApproval == expectedFirst) "approval changed the reference"

  let items := #[second, first]
  let refs ← asIO (batchReferences items)
  check (toJson refs == Json.arr #[
    Json.mkObj [("id", toJson second.id), ("proofRef", toJson secondRef)],
    Json.mkObj [("id", toJson first.id), ("proofRef", toJson firstRef)]]) "reference fields and order"

  let firstProof ← asIO (unpack Invocation proposal.proof)
  let secondProof ← asIO (unpack Invocation second.presentation.proof)
  let unrelated := firstProof.input ++ "." ++ secondProof.signature
  let structural : Request := { first with presentation := { proposal with proof := unrelated } }
  check ((← asIO (batchReferences #[structural])) == #[⟨first.id, sha unrelated⟩])
    "reference extraction required a valid signature"
  let malformed : Request := { second with presentation := { second.presentation with proof := "bad" } }
  let wrongKind := { malformed with presentation := { second.presentation with proof := f.chain.head! } }
  for invalid in [#[], #[first, { second with id := "bad id" }], #[first, { second with id := first.id }],
                  #[first, { first with id := second.id }], #[first, malformed], #[first, wrongKind]] do
    refuses (asIO (batchReferences invalid))

  let proofRefs := refs.map (·.proofRef)
  let pending ← reservations f.path anchor proofRefs
  check (toJson pending.head == toJson anchor && pending.results ==
    #[.noMatchingAllow secondRef, .noMatchingAllow firstRef]) "reference extraction recorded a decision"
  check ((← inspectGrants f.path f.chain).grants == limits) "reference extraction changed allowances"

  let #[secondResult, firstResult] ← authorizeBatch f.path items
    | throw (IO.userError "expected two batch decisions")
  expect secondResult.decision "allow"
  expect firstResult.decision "allow"
  check (secondResult.id == second.id && firstResult.id == first.id) "batch decision order"
  let (some secondReceipt, some firstReceipt) := (secondResult.decision.receipt?, firstResult.decision.receipt?)
    | throw (IO.userError "missing batch receipt")
  let report ← reservations f.path anchor proofRefs
  check (report.results == #[.matchingAllow secondRef secondReceipt.event.id secondReceipt.event.seq,
    .matchingAllow firstRef firstReceipt.event.id firstReceipt.event.seq] && report.head.count == anchor.count + 2 &&
    report.head.checkpoint == firstReceipt.hash) "saved references did not match submitted reservations"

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
    ("shared parent allowance", siblingsJourney), ("preview balances and final authorization", previewBalancesJourney),
    ("preview validation and unpriced allowance", previewValidationJourney),
    ("grant inspection balances", inspectionBalancesJourney), ("grant inspection withdrawals", inspectionStopsJourney),
    ("successful replacement and shared debit", replacementJourney), ("expiry", expiryJourney),
    ("six independent transactions", race), ("audit and recovery", auditJourney),
    ("batch boundaries and order", batchJourney), ("pre-submission references", batchReferencesJourney),
    ("archived checkpoint continuity", continuityJourney),
    ("verified reservation lookup", reservationJourney)]
  for (name, run) in journeys do
    usingFixture run
    IO.println ("PASS " ++ name)
  IO.println (← Example.run).compress
