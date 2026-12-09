# SIP-036 - Stop unsupported block reward indexing

Status: targeted incident fix, 2026-12-02; not the Blockscout upgrade WIP.

## Evidence and scope

After disk recovery and Besu restart, Docker resolves besu correctly. The
remaining Blockscout block_reward errors are JSON-RPC -32604 Method not enabled.
The official installed tag v9.0.2 calls trace_block to fetch beneficiaries;
Besu intentionally exposes ETH,NET,WEB3 only. Disabling internal transaction
indexing does not also disable the independent block reward fetcher.

Set INDEXER_DISABLE_BLOCK_REWARD_FETCHER=true on explorer-backend only.
This disables Blockscout reward fetching/statistics, not chain consensus,
validator configuration, genesis rewards, wallet balances or transaction fees.
Do not enable TRACE/DEBUG or globally disable the indexer as a workaround.
Historical reward rows are not deleted or rewritten by this configuration.

BlockCert main7be3f9d inspected read-only: src/routes/rpc.ts allows normal
ETH/NET/WEB3 methods; src/chains/evm/adapter.ts reads receipts, blocks, event
logs and contracts. No block_reward or trace_block dependency found. This is
source inspection, not a new end-to-end certification transaction test.

## Verification

Validate resolved Compose using synthetic values only: reward flag true,
ordinary indexing not disabled, RPC namespaces unchanged and log rotation
retained. Negative configurations must fail the guard. On deployment verify
flag in the actual container, absence of repeated block_reward errors in a
fresh log interval and continued block indexing. Configuration tests alone
do not certify the image runtime or production deployment.

## Rollout

Back up the VPS Compose, add the flag under explorer-backend.environment,
validate with docker compose config -q and recreate only explorer-backend
with --no-deps --no-build --pull never. Preserve json-file rotation 20m/3.
No database, Besu, gateway or volume recreation. No docker daemon restart.
Rollback only the flag and recreate the backend; leave rotation enabled.
Do not repeatedly truncate Docker log files as an operational solution.

## Sources

Verified against official Blockscout v9.0.2 source on 2026-12-02:
- https://github.com/blockscout/blockscout/blob/v9.0.2/config/runtime.exs
- https://github.com/blockscout/blockscout/blob/v9.0.2/apps/ethereum_jsonrpc/lib/ethereum_jsonrpc/fetched_beneficiaries.ex
- https://github.com/blockscout/blockscout/blob/v9.0.2/apps/indexer/lib/indexer/fetcher.ex

## Production confirmation, 2026-12-02

The operator applied the flag and recreated only explorer-backend. printenv
returned true; the supplied startup interval contained no block_reward errors.
Independent read-only checks: block133599 at10:09:25 UTC advanced to133601
at10:09:35 UTC; stats API returned200. No transaction submitted. This short
observation is not long-term monitoring or a complete BlockCert E2E test.
The separate genesis-data warning does not justify resetting the chain.
