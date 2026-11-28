# Numista Mainnet Operator Runbook

This runbook covers promotion of the existing Numista chain and its existing
database. It is not evidence that the chain is ready or permission to replace
the node binaries. Do not proceed past a failed gate.

## Current gate status

As of 2026-11-28 (latest check):

- The consensus and production-selector changes in the current workspace are
  uncommitted.
- CMake Tools could not configure the project, even after installing the
  missing Ninja executable; no build or test has completed, and no daemon
  binary is available in the workspace.
- TCP connections to Oracle P2P port `79.72.95.24:48080` succeed, but the
  peer sends no initial bytes before a client handshake. This verifies TCP
  reachability only, not a Cryptonote P2P handshake or network consensus.
- The documented Oracle HTTP RPC endpoint at `79.72.95.24:48081` timed out
  from the development workspace. The Home RPC endpoint has not been
  provided.
- No backup or two-node database verification has been performed here.

Therefore production cutover is **blocked**. The previously built binaries
must not be treated as compatible with the changed consensus rules.

## Gate 1: Freeze and validate the release candidate

1. Review the complete source changes, especially reward calculation,
   production-network selection, and all reward call sites.
2. Resolve CMake configuration in the approved build environment. Build from
   a clean, recorded source commit using the project's supported build
   pipeline. Record the commit ID, compiler/toolchain, build log, and binary
   SHA-256. Build the daemon and wallet from that same commit.
3. Run the focused block-reward tests and the relevant consensus, asset, RPC,
   and wallet suites. Required reward assertions:
   - Numista uses the unchanged emission formula until it reaches the normal
     0.3 NUM/minute Monero tail.
   - At the transition where the formula would fall below that tail, Numista
     uses a 2 NUM/minute floor (4 NUM per 120-second block).
   - Monero retains its 0.3 NUM/minute floor.
4. Do not continue if configuration, build, or tests fail. Do not substitute
   an old binary. Both nodes must receive byte-identical approved binaries.

## Gate 2: Record both nodes' current chain state

Run these read-only checks **on each node itself**, so RPC can remain bound to
loopback. Use the actual local daemon RPC port; Numista's default is `48081`.
Do not expose unrestricted daemon RPC to the public internet.

```sh
curl --fail-with-body --silent --show-error \
  http://127.0.0.1:48081/get_info

curl --fail-with-body --silent --show-error \
  -H 'Content-Type: application/json' \
  --data '{"jsonrpc":"2.0","id":"0","method":"get_last_block_header"}' \
  http://127.0.0.1:48081/json_rpc
```

Save the responses securely with a timestamp before stopping either node.
Record `nettype`, `height`, `top_block_hash`, `version`, and synchronization
state from `get_info`, plus the last-block header. Both nodes must be on the
same expected chain and agree on height and tip hash before the maintenance
window. Investigate any disagreement before proceeding.

## Gate 3: Back up and verify the existing databases

1. Agree on a maintenance window. Stop mining and game transaction submission.
2. Stop each daemon cleanly using that host's actual service manager.
3. Identify the **effective** Numista data directory from the running service
   configuration and logs; do not assume the OS default. In this source,
   `--numista-mainnet` selects the legacy `numista-testnet` data subdirectory.
   When `--data-dir` is supplied, use the same root value the existing service
   uses; the network selection appends that subdirectory. Do not accidentally
   append it twice or point at an empty directory.
4. With the daemon stopped, make a complete copy/archive of each node's
   effective data directory to separate, access-controlled storage. Do not
   copy a live LMDB database. Verify each archive can be listed/read and
   record its SHA-256. Keep a second copy outside the host if available.
5. Test restoring a backup to a separate, isolated location. Never start the
   restored copy with access to production peers.

Keep the recorded pre-upgrade height and tip hash with the backup metadata.
Do not delete or overwrite the original database or either verified backup.

## Gate 4: Upgrade and verify the two-node network

Use the approved service configuration and the exact existing data root on
each host. The essential daemon options are:

```text
--numista-mainnet
--p2p-bind-port 48080
--rpc-bind-ip 127.0.0.1
--rpc-bind-port 48081
```

On the Home node, also configure:

```text
--add-peer <79.72.95.24>:48080
```

The Oracle must accept P2P on port `48080`; leave the daemon's P2P bind address
at its host-appropriate setting. Keep daemon RPC (`48081`) loopback/private.
Port `48082` is the configured ZMQ RPC port, **not** the HTTP daemon RPC port.
Do not use `--mainnet` (that selects Monero mainnet) or initialize an empty
data directory.

Start the Oracle with the approved binary first, then start Home. On each
host, repeat the read-only RPC checks from Gate 2. Confirm:

- `nettype` identifies the intended Numista network.
- The database opened at the recorded existing chain height, with no new
  genesis or reset.
- Once Home has synced, both nodes report the same height and tip hash.
- Peer status shows the intended two-node connection and logs contain no
  consensus, database, or repeated disconnect errors.
- `get_info.version` matches the approved release, and the installed daemon
  binary's SHA-256 on each host matches the recorded release hash.

If any check fails, stop both nodes, preserve logs and database copies, and
do not submit transactions or mine blocks. Diagnose from copies and restore
only from the verified backups under an operator-approved rollback plan.

## Gate 5: Game, operations, and final go/no-go

1. Keep wallet RPC, issuer credentials, and unrestricted daemon RPC private.
   The game backend should expose only authenticated, narrow application
   routes; it must not forward raw wallet RPC to browsers.
2. Validate read-only game integration (asset record/balance, username key,
   wallet balance, and generated-supply reporting) against the Numista
   daemon. Do not create a production test asset or submit a test transfer
   unless the owner explicitly approves the transaction and its consequences.
3. Confirm monitoring/alerts, independent backups, recovery contacts, an
   incident procedure, and a rollback plan. Record the release commit and
   binary hashes in the operations log.
4. The owner/operator reviews the recorded test results, backup evidence,
   node agreement, RPC boundaries, and game integration, then issues the final
   production go/no-go. A request to prepare this runbook is not itself proof
   that these gates passed.

## Current result

The local build/configuration, node reachability, Home-node endpoint, and
backup evidence are still outstanding. Do not mark this network mainnet-ready
until those results are recorded and all gates pass.
