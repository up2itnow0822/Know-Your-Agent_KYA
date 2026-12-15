# Know Your Agent (KYA) · WebMCP ID 2

For developers who run tools called by AI agents. Check the enrolled worker, the user's delegation and the actual operation together. Keep one allowance across handoffs. Require independent approval for sensitive operations.

| Claim | Evidence |
| --- | --- |
| Standalone Linux authorization and a temporary demo | Main.lean and AgentId/Example.lean |
| Scoped delegation and shared limits | AgentId/Model.lean and Acceptance.lean |
| Independent batch decisions and checkpoint continuity | scripts/exercise.sh |
| Optional Node.js compatibility | scripts/interop.mjs |

Local operators can count allow and deny events. No external analytics.

Release candidate for local evaluation on one authoritative ledger per tenant and HTTPS origin.
