import AgentId.Batch

-- Report the kernel assumptions of the pure authorization and accounting theorems.
#print axioms AgentId.capacity_matches_debit
#print axioms AgentId.remaining_accounts_for_usage
#print axioms AgentId.debit_preserves_limits
#print axioms AgentId.debit_consumes_remaining
#print axioms AgentId.last_call_consumes_allowance
#print axioms AgentId.handoff_limits
#print axioms AgentId.no_extra_permission
#print axioms AgentId.handoff_preserves_context
#print axioms AgentId.no_extra_budget
#print axioms AgentId.batch_references_preserve_ids
