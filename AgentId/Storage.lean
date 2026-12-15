namespace AgentId

/-- Native SQLite transaction. The handle is usable only inside `withLedger`. -/
opaque Store : Type := Unit

@[extern "agentid_begin"]
private opaque beginLedger (path : @& String) (create : Bool) : IO Store

@[extern "agentid_end"]
private opaque finishLedger (db : @& Store) (commit : Bool) : IO Unit

namespace Store

@[extern "agentid_read"]
opaque read (db : @& Store) (key : @& String) : IO (Option String)

@[extern "agentid_write"]
opaque write (db : @& Store) (key value : @& String) : IO Unit

@[extern "agentid_erase"]
opaque erase (db : @& Store) (key : @& String) : IO Unit

@[extern "agentid_expiring"]
opaque expiring (db : @& Store) (key value : @& String) (expires : UInt64) : IO Unit

@[extern "agentid_prune"] opaque prune (db : @& Store) (now : UInt64) : IO Unit
@[extern "agentid_pending"] opaque pending (db : @& Store) : IO UInt64

end Store

/-- Begin an immediate transaction and return a result only after a successful commit.
A failed action rolls back. Both paths close the underlying connection. -/
def withLedger (path : String) (create : Bool) (act : Store → IO α) : IO α := do
  let db ← beginLedger path create
  let result ← try act db
    catch err =>
      finishLedger db false
      throw err
  finishLedger db true
  return result

end AgentId
