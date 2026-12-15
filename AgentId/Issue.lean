import AgentId.Wire

open Lean
namespace AgentId

structure Terms where
  holder : Identity
  scopes : List Scope
  calls : Nat
  budget? : Option Money := none
  depth? : Option Nat := none
  ttl? : Option Nat := none
  deriving FromJson, ToJson

structure RootRequest extends Terms where
  tenant : String
  audience : String
  principal : String
  mission : String
  deriving FromJson, ToJson

private def makeGrant (key : Signer) (req : RootRequest) (t : Nat)
    (parent? : Option String := none) : IO Grant := do
  let g : Grant := {
    iss := key.identity.did, aud := req.audience, tenant := req.tenant
    iat := t, exp := t + req.ttl?.getD 900, jti := ← fresh
    sub := req.holder.did, cnf := ⟨thumbprint req.holder.x⟩
    principal := req.principal, mission := req.mission, scopes := req.scopes
    calls := req.calls, depth := req.depth?.getD 0, budget? := req.budget?, parent?
  }
  unless validKey req.holder.x && validGrant g && timely g.toCommon t 900 do
    throw (IO.userError "invalid grant")
  return g

def issueGrant (key : Signer) (req : RootRequest) : IO String := do
  signToken key (← makeGrant key req (← now))

def delegateGrant (key : Signer) (parent : String) (terms : Terms) : IO String := do
  let t ← now
  let p := (← asIO (unpack Grant parent)).value
  let req : RootRequest := {
    toTerms := { terms with ttl? := some (terms.ttl?.getD (p.exp - t)) }
    tenant := p.tenant, audience := p.aud, principal := p.principal, mission := p.mission
  }
  let child ← makeGrant key req t (some (sha parent))
  unless validGrant p && timely p.toCommon t 900 && narrower child p &&
    p.cnf.jkt == thumbprint key.identity.x do throw (IO.userError "delegation")
  signToken key child

def present (key : Signer) (chain : List String) (nonce : String) (op : Operation) : IO Presentation := do
  let t ← now
  let some raw := chain.getLast? | throw (IO.userError "empty chain")
  let g := (← asIO (unpack Grant raw)).value
  unless chain.length ≤ 4 && hashOK nonce && validGrant g && timely g.toCommon t 900 &&
    g.sub == key.identity.did && g.cnf.jkt == thumbprint key.identity.x do
    throw (IO.userError "presentation rejected")
  let p : Invocation := {
    iss := key.identity.did, tenant := g.tenant, aud := g.aud, iat := t, exp := min (t+60) g.exp
    jti := ← fresh, grant := sha raw, nonce, operation := ← asIO (intent op g.aud)
  }
  return { chain, proof := ← signToken key p }

def approve (key : Signer) (req : Presentation) (op : Operation) : IO Presentation := do
  let t ← now
  let p := (← asIO (unpack Invocation req.proof)).value
  let operation ← asIO (intent op p.aud)
  unless timely p.toCommon t 60 && operation == p.operation do throw (IO.userError "operation")
  let a : Approval := {
    iss := key.identity.did, aud := p.aud, tenant := p.tenant, iat := t, exp := p.exp
    jti := ← fresh, proof := sha req.proof, operation
  }
  return { req with approval? := some (← signToken key a) }

def publicDocument (i : Identity) : Except String Json := do
  ensure (validDid i.did && validKey i.x)
  let ref := i.did ++ "#" ++ thumbprint i.x
  let key := Json.mkObj [("kty", "OKP"), ("crv", "Ed25519"), ("x", i.x)]
  let vm := Json.mkObj [("id", ref), ("controller", i.did),
    ("type", "JsonWebKey2020"), ("publicKeyJwk", key)]
  return Json.mkObj [
    ("@context", toJson ["https://www.w3.org/ns/did/v1", "https://w3id.org/security/suites/jws-2020/v1"]),
    ("id", i.did), ("verificationMethod", toJson [vm]),
    ("authentication", toJson [ref]), ("assertionMethod", toJson [ref])]

end AgentId
