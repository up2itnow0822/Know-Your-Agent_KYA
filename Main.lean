import AgentId
import AgentId.Cli
import AgentId.Example

open Lean AgentId

private def input : IO Json := do
  let stream ← IO.getStdin
  let mut data := ByteArray.empty
  repeat
    let part ← stream.read 65536
    if part.isEmpty then break
    data := data ++ part
    if data.size > 2097152 then throw (IO.userError "input limit")
  let some s := String.fromUTF8? data | throw (IO.userError "invalid encoding")
  let .ok j := Json.parse s | throw (IO.userError "invalid JSON")
  return j

private def param [FromJson α] [ToJson α] (j : Json) (key : String) : IO α := do
  asIO (strict (j.getObjValD key))

private def signing (command file name : String) : IO Json := do
  let key ← fileSigner file name
  let data ← input
  match command with
  | "issue" => return toJson (← issueGrant key (← asIO (strict data)))
  | "delegate" => return toJson (← delegateGrant key (← param data "parent") (← param data "terms"))
  | "present" => return toJson (← present key (← param data "chain") (← param data "nonce")
      (← param data "operation"))
  | "approve" => return toJson (← approve key (← param data "presentation") (← param data "operation"))
  | _ => throw (IO.userError "unknown command")

private structure InspectRequest where
  chain : List String
  deriving FromJson, ToJson

private structure ReservationQuery where
  anchor : Checkpoint
  proofRefs : Array String
  deriving FromJson, ToJson

private def readBatch (data : Json) : IO (Array Request) := do
  let .ok items := data.getArr? | throw (IO.userError "expected array")
  unless 0 < items.size && items.size ≤ 64 do throw (IO.userError "invalid batch size")
  items.mapM fun item => asIO (strict item)

private def ledger (command path : String) : IO Json := do
  let data ← input
  match command with
  | "init" => initializeGate path (← asIO (strict data))
  | "policy" => updatePolicy path (← asIO (strict data))
  | "enroll" => return toJson (← enroll path (← asIO (strict data)))
  | "status" => return ← keyStatus path (← param data "kid")
  | "inspect" =>
    let req : InspectRequest ← asIO (strict data)
    return toJson (← inspectGrants path req.chain)
  | "challenge" => return toJson (← challenge path (← asIO (strict data)))
  | "audit-from" => return ← audit path none (some (← asIO (strict data)))
  | "reservations" =>
    let query : ReservationQuery ← asIO (strict data)
    return toJson (← reservations path query.anchor query.proofRefs)
  | "batch" => return toJson (← authorizeBatch path (← readBatch data))
  | "authorize" => return toJson (← authorize path (← param data "presentation") (← param data "operation"))
  | "review" => return toJson (← review path (← param data "presentation") (← param data "operation"))
  | "preview" => return toJson (← preview path (← param data "presentation") (← param data "operation"))
  | "withdraw" => withdraw path (← param data "kind") (← param data "value")
  | "history" => return toJson (← history path (← param data "after") (← param data "limit"))
  | _ => throw (IO.userError "unknown command")
  return Json.mkObj [("status","ok")]

private def dispatch (args : List String) : IO Json := do
  match args with
  | ["demo"] => Example.run
  | ["references"] => return toJson (← asIO (batchReferences (← readBatch (← input))))
  | ["doctor"] =>
    let _ ← Example.run
    return Json.mkObj [("status","ready"),("lean", Lean.versionString),("profile","webmcp-id/2")]
  | ["explain", reason] =>
    let some explanation := Cli.explain reason | throw (IO.userError "unknown denial reason")
    return explanation
  | ["keygen", file, name] =>
    unless validDid name do throw (IO.userError "invalid DID")
    return toJson (Identity.mk name (← createKey file))
  | ["public", file, name] => return toJson (← fileSigner file name).identity
  | ["document", file, name] => asIO (publicDocument (← fileSigner file name).identity)
  | ["audit", path] => audit path
  | ["audit", path, expected] => audit path (some expected)
  | [command, file, name] => signing command file name
  | [command, path] => ledger command path
  | _ => throw (IO.userError "use agent-id --help")

private def run (args : List String) : IO UInt32 := do
  try
    let result ← dispatch args
    IO.println result.compress
    if args.head? == some "authorize" && result.getObjValD "allowed" != toJson true then return 1
    return 0
  catch err =>
    IO.eprintln ("agent-id: " ++ err.toString)
    return 2

def main (args : List String) : IO UInt32 := do
  match args with
  | ["--help"] => IO.println Cli.help; return 0
  | ["--version"] => IO.println Cli.version; return 0
  | command :: operands =>
    let some usage := Cli.findCommand command | do
      IO.eprintln "agent-id: unknown command. Run agent-id --help."
      return 2
    if operands == ["--help"] then
      IO.println usage.help
      return 0
    unless usage.accepts operands.length do
      IO.eprintln ("Usage: " ++ usage.usage ++ "\nRun agent-id " ++ usage.name ++ " --help for details.")
      return 2
    run args
  | [] =>
    IO.eprintln "Usage: agent-id COMMAND [ARGS]\nRun agent-id --help for commands."
    return 2
