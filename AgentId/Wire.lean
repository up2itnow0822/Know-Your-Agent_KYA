import AgentId.Model
import AgentId.Crypto
import Std.Time

open Lean
namespace AgentId

def now : IO Nat := do
  return (← Std.Time.Timestamp.now).toSecondsSinceUnixEpoch.val.toNat

def ensure (ok : Bool) (reason := "invalid") : Except String Unit :=
  if ok then .ok () else .error reason

def strict [FromJson α] [ToJson α] (j : Json) : Except String α := do
  let .ok parsed := fromJson? (α := α) j | throw "invalid"
  ensure (toJson parsed == j)
  return parsed

def asIO (e : Except String α) : IO α :=
  match e with
  | .ok value => pure value
  | .error reason => throw (IO.userError reason)

def shortId (s : String) : Bool :=
  s.length ≤ 160 && s.toList.head?.any Char.isAlphanum &&
    s.toList.all fun c => c.isAlphanum || "_.:/-".contains c

def hostOK (name : String) : Bool :=
  let labels := name.splitOn "."
  name.length ≤ 253 && labels.length ≥ 2 && labels.getLast?.any (fun s => s.toList.any Char.isLower) &&
    labels.all fun s => s.length ≥ 1 && s.length ≤ 63 && !s.startsWith "-" && !s.endsWith "-" &&
      s.toList.all fun c => c.isLower || c.isDigit || c == '-'

def validDid (s : String) : Bool :=
  match s.splitOn ":" with
  | "did" :: "web" :: host :: parts =>
    s.length ≤ 320 && hostOK host && parts.all fun p =>
      p.length ≥ 1 && p.length ≤ 64 && p.toList.all fun c => c.isAlphanum || "_-".contains c
  | _ => false

def validOrigin (s : String) : Bool :=
  s.startsWith "https://" && hostOK (s.drop 8).copy

def hashOK (s : String) : Bool := s.length == 43 && (shaBody s).isSome

def validMoney (m : Money) : Bool :=
  m.currency.length == 3 && m.currency.toList.all Char.isUpper &&
    m.minor > 0 && m.minor ≤ 9007199254740991

def validScope (s : Scope) : Bool :=
  shortId s.action && shortId s.resource && ["POST", "GET", "PATCH", "PUT", "DELETE"].contains s.method

def validPolicy (p : Policy) : Bool :=
  let scopes := p.rules.map Rule.toScope
  validOrigin p.audience && validDid p.authority && shortId p.version && shortId p.tenant &&
    !scopes.isEmpty && scopes.length ≤ 256 && scopes.eraseDups.length == scopes.length &&
    p.rules.all fun r => validScope r.toScope && r.maxCharge?.all validMoney &&
      r.approver?.all (fun a => validDid a && a != p.authority) &&
      r.principals?.all fun ps => !ps.isEmpty && ps.length ≤ 256 && ps.all shortId

def validGrant (g : Grant) : Bool :=
  validDid g.iss && validDid g.sub && validOrigin g.aud && shortId g.tenant &&
  shortId g.principal && shortId g.mission && hashOK g.cnf.jkt && g.parent?.all hashOK &&
  g.calls > 0 && g.calls ≤ 1000000 && g.depth ≤ 3 && g.budget?.all validMoney &&
  !g.scopes.isEmpty && g.scopes.length ≤ 16 && g.scopes.all validScope

def timely (c : Common) (t ttl : Nat) : Bool :=
  c.iat > 0 && c.iat ≤ t && t < c.exp && c.exp ≤ c.iat + ttl && hashOK c.jti

def obj (parts : List (String × String)) : String :=
  "{" ++ String.intercalate "," (parts.map fun (k,v) => (toJson k).compress ++ ":" ++ v) ++ "}"

def ordered (j : Json) (fields : List String) : String :=
  obj (fields.filterMap fun key => (j.getObjVal? key).toOption.map fun v => (key, v.compress))

def scopeFields := ["action", "resource", "method"]
def commonFields := ["iss", "aud", "tenant", "iat", "exp", "jti"]

def grantFields := commonFields ++
  ["sub", "cnf", "principal", "mission", "scopes", "calls", "budget", "depth", "parent"]

def canonical (j : Json) (fields : List String) : String :=
  obj (fields.filterMap fun key => (j.getObjVal? key).toOption.map fun v =>
    if key == "scopes" then
      let items := (v.getArr?.toOption.getD #[]).toList.map (ordered · scopeFields)
      (key, "[" ++ String.intercalate "," items ++ "]")
    else (key, v.compress))

def thumbprint (x : String) : String :=
  sha (Json.mkObj [("crv", "Ed25519"), ("kty", "OKP"), ("x", x)]).compress

def intent (op : Operation) (audience : String) : Except String String := do
  ensure (validScope op.toScope && op.charge?.all validMoney)
  ensure (["application/json", "application/octet-stream", "text/plain"].contains op.contentType)
  ensure (validOrigin audience && op.target.startsWith (audience ++ "/") &&
    op.target.length ≤ 2048 && op.target.toList.all (fun c =>
      c.toNat ≥ 33 && c.toNat ≤ 126 && !"#\\\"<>".contains c)) "wrong_context"
  let some body := shaBody op.body | throw "invalid"
  return sha (ordered (toJson { op with body := body }) (scopeFields ++ ["target","contentType","body","charge"]))

class Wire (α : Type) where
  kind : String
  fields : List String

instance : Wire Grant := ⟨"grant", grantFields⟩
instance : Wire Invocation := ⟨"invocation", commonFields ++ ["grant","operation","nonce"]⟩
instance : Wire Approval := ⟨"approval", commonFields ++ ["proof","operation"]⟩

def typeName (α : Type) [Wire α] := "webmcp-" ++ Wire.kind (α := α) ++ "-v2+jwt"

def signingInput [Wire α] [ToJson α] (kid : String) (value : α) : String :=
  let header : Header := { typ := typeName α, kid }
  encode (ordered (toJson header) ["alg","typ","kid"]) ++ "." ++
    encode (canonical (toJson value) (Wire.fields (α := α)))

structure Signed (α : Type) where
  kid : String
  value : α
  input : String
  signature : String
  ref : String

def parsePart [FromJson α] [ToJson α] (s : String) : Except String α := do
  let some raw := decode s | throw "invalid"
  let .ok j := Json.parse raw | throw "invalid"
  strict j

def unpack (α : Type) [FromJson α] [ToJson α] [Wire α] (raw : String) : Except String (Signed α) := do
  ensure (raw.utf8ByteSize ≤ 12288)
  let [head, body, sig] := raw.splitOn "." | throw "invalid"
  let h : Header ← parsePart head
  ensure (hashOK h.kid && sig.length == 86)
  let value : α ← parsePart body
  let input := signingInput h.kid value
  ensure (input == head ++ "." ++ body)
  return ⟨h.kid, value, input, sig, sha raw⟩

structure Signer where
  identity : Identity
  signMessage : String → IO String

def fileSigner (path name : String) : IO Signer := do
  unless validDid name do throw (IO.userError "invalid DID")
  return ⟨⟨name, ← publicKey path⟩, sign path⟩

def signToken [Wire α] [ToJson α] (key : Signer) (value : α) : IO String := do
  let input := signingInput (thumbprint key.identity.x) value
  let signature ← key.signMessage input
  unless input.utf8ByteSize + 87 ≤ 12288 && verifySig key.identity.x input signature do
    throw (IO.userError "signature rejected")
  return input ++ "." ++ signature

end AgentId
