namespace AgentId

/-- Canonical, unpadded base64url of the UTF-8 bytes. -/
@[extern "agentid_encode"] opaque encode (s : @& String) : String

@[extern "agentid_decode_bytes"] private opaque decodeBytes (s : @& String) : Option ByteArray

/-- Reject noncanonical base64url or ill-formed UTF-8. -/
def decode (s : String) : Option String :=
  (decodeBytes s).bind String.fromUTF8?

@[extern "agentid_sha"] opaque sha (s : @& String) : String

/-- Hash arbitrary binary data represented as base64url, up to 1 MiB decoded. -/
@[extern "agentid_sha_body"] opaque shaBody (s : @& String) : Option String

@[extern "agentid_valid_key"] opaque validKey (x : @& String) : Bool

@[extern "agentid_verify_sig"]
opaque verifySig (x message sig : @& String) : Bool

@[extern "agentid_fresh"] opaque fresh : IO String

/-- Exclusively create a private seed file. Only the public key enters Lean. -/
@[extern "agentid_create_key"] opaque createKey (path : @& String) : IO String
@[extern "agentid_public_key"] opaque publicKey (path : @& String) : IO String
@[extern "agentid_sign"] opaque sign (path message : @& String) : IO String

end AgentId
