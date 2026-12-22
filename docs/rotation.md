# Rotate a worker and check its remaining authority

Use `agent-id inspect DB` to check a particular grant chain from private broker records. Supply the exact compact grants in root-to-leaf order. A root by itself answers for that root, including usage already charged by its descendants. A chain ending at a worker adds that worker’s own remaining calls and funds. The rows constrain the same work, so keep their allowances separate.

The result includes an observation time, the authority, principal and mission, and each holder’s DID, key ID, grant reference, expiry and remaining allowance. `stops` reports withdrawals affecting the supplied chain. Each stop names its withdrawal kind and target and the first affected grant, `fromGrant`. The stop applies through that grant’s descendants. A stopped chain can still show a positive balance. It has no authority to execute that work. Inspection verifies an unexpired chain against the authoritative ledger. It covers only the submitted grants and requires no proposal or signer. Use broker records to find other issued grants.

From the extracted native archive, run the local rehearsal with Bash, jq and GNU coreutils.

```sh
bash scripts/check-rotation.sh ./agent-id
```

From a source checkout, the script defaults to `.lake/release/agent-id`. It uses disposable keys and a local ledger, simulates independent approval, and performs no invoice or network operation. Two workers reserve USD 4.00 and USD 2.00 from a USD 7.00 planner grant. The drill shows USD 1.00 left on the shared parent, rotates one worker’s key, and checks that retirement and mission cancellation stop queued approvals. Inspection leaves the audit head unchanged.

## Carry forward the surviving allowance

Use the [installed executable](install.md#install-both-packages-and-check-their-versions) in `WEBMCP_AGENT_ID`. In the protected broker records directory, set `db` to the absolute path of the private ledger for this tenant and audience. The `*.grant` files below contain one compact grant each, encoded as a JSON string. Keep the grant files and inspection results private. Pass grants over standard input.

```sh
jq -s '{chain:.}' planner.grant | "$WEBMCP_AGENT_ID" inspect "$db"
jq -s '{chain:.}' planner.grant retiring-worker.grant | "$WEBMCP_AGENT_ID" inspect "$db"
```

1. Pause affected work and issuance at the broker. Verify the replacement key and enroll it under the same DID and role. Use `status` with the new key ID to confirm the new pin is active. If the old key can no longer be trusted, retire it immediately.
2. Retire the old key. Inspect the stopped path and its surviving parent again. The old worker could have made a final reservation before retirement. Reconcile its outstanding work and the broker's consent records before computing replacement limits.
3. Delegate a fresh child from the surviving parent. Keep its ceilings within the reconciled consent and remaining allowance. In the drill the old worker had one call and USD 2.00 left, and the planner had two calls and USD 1.00 left. The replacement receives one call and USD 1.00. Reissuing the root would create a separate allowance. If the parent cannot survive, reconcile already spent and outstanding authority with the broker before authorizing a new root.
4. Compare the replacement grant's `holderKeyId` to the enrolled key. Confirm the same parent grant reference and check the current counters. Require a fresh presentation and any necessary independent approval for replacement work. The receiving tool still calls `authorize` immediately before the effect.

The following command permanently retires the old key in step 2. Use the old key ID returned by `enroll` as a JSON string. Skip the withdrawal if it was already committed.

```sh
jq '{kind:"retire",value:.}' retiring-worker.kid | "$WEBMCP_AGENT_ID" withdraw "$db"
jq -s '{chain:.}' planner.grant retiring-worker.grant | "$WEBMCP_AGENT_ID" inspect "$db"
```

After delegating the replacement grant, check the new path.

```sh
jq -s '{chain:.}' planner.grant replacement-worker.grant | "$WEBMCP_AGENT_ID" inspect "$db"
```

A replacement key can remain active even when its mission is cancelled. Apply the appropriate withdrawal for the work being stopped, pause further issuance at the broker, and recall work already dispatched through the downstream service. Use the business system to find effects already committed. If an authorization response was lost, follow the [reconciliation procedure](reconciliation.md).
