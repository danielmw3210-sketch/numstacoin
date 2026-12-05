# Numista (`NUM`) — Dual-Layer Privacy & High-Throughput Blockchain Architecture

Numista is a CryptoNote/Monero-derived Layer-1 privacy chain with a separate
Solana-style Layer-2 execution prototype. Numista has its own network identity
and address prefixes; it is not Monero mainnet. Use `--numista-mainnet` to select
the Numista production profile. The profile and consensus code are in this
repository, but that does not by itself establish that a production node is
currently online, synchronized, or ready for an upgrade. See the
[mainnet operator runbook](docs/NUMISTA_MAINNET_OPERATOR_RUNBOOK.md) for the
latest operational gates.

> **Deployment status:** The Layer-2 runtime, two-way bridge, and Hardfork v2
> work described here are experimental on `exp/solana-l2-privacy-bridge`.
> Hardfork v2 is configured for testnet/stagenet, not activated on the
> production profile. The L2 now verifies real KawPow shares and exposes
> KawPow-compatible Stratum jobs for external GPU miners, but physical GPU
> miner compatibility and production operation have not been verified. Do not
> treat either layer as production-ready on the basis of the implementation or
> test suite alone.

## Architecture at a glance

| Layer | What it provides | Current status |
|---|---|---|
| **Layer 1 — Numista Core** | CryptoNote private payments, RingCT, stealth addresses, peer-to-peer consensus, and the NUM emission schedule. | Production network profile and protocol code exist; live operation and upgrade readiness require operator verification. |
| **Layer 2 — Solana-style runtime** | Public ed25519 accounts, programs, ~1-second slots, staking, checkpoint proofs, game execution, and a privacy bridge to L1. | Experimental branch/testnet prototype; not a public L2 mainnet. |

Layer 1 retains the privacy properties of a CryptoNote transaction: public
addresses are not the public account/state model used by the experimental L2.
Layer 2 uses transparent accounts and program state. Its periodic state-root
anchors connect the execution history to L1; deposits and withdrawals are
intended to bridge between the two models.

## Layer 1 — Numista Core Protocol

### Privacy, consensus timing, and emission

- **Privacy:** CryptoNote/Monero-based transactions use RingCT and stealth
  addresses. L1 transaction amounts are not exposed as ordinary public account
  balances.
- **Block target:** 120 seconds (`DIFFICULTY_TARGET_V2`).
- **Tail emission:** Numista preserves the existing emission calculation until
  it reaches the usual 0.3 NUM/minute Monero tail. At that transition, the
  Numista floor is **2 NUM/minute**, equivalent to **4 NUM per 120-second
  block**. One NUM is `10^12` atomic units. Monero retains its own 0.3
  NUM/minute floor.
- **Networking:** Numista uses its own network ID and production address
  prefixes. `--numista-mainnet` selects this network; `--mainnet` selects
  Monero mainnet instead. Do not combine network flags.

### Mainnet node ports and peering

The Numista production profile configures these daemon ports:

| Service | Port | Notes |
|---|---:|---|
| P2P | `48080` | Numista peer-to-peer traffic. |
| Daemon JSON-RPC | `48081` | HTTP RPC; keep private or loopback-bound. |
| ZMQ RPC | `48082` | ZMQ endpoint, **not** HTTP JSON-RPC and not a separate restricted-HTTP port. |
| Wallet RPC | Operator-selected | Configure with the wallet RPC server's `--rpc-bind-port`; keep it private and authenticated. `48083` is used by the isolated testnet runner only as its local wallet-RPC port (`58083`), not as a production-profile default. |

The daemon's `--restricted-rpc` is an access mode, not a separate service
assigned to port `48082`. Do not expose unrestricted daemon RPC or wallet RPC
to the public internet.

There are no Numista DNS/fallback seed peers configured. Nodes can be peered
explicitly, for example:

```sh
numistad --numista-mainnet --add-peer 79.72.95.24:48080
```

The address is a peer endpoint, not a guarantee of current availability or
successful synchronization. Verify the P2P handshake, peer status, height, and
top block hash on the nodes themselves. The operator runbook reports that TCP
reachability alone did not establish a successful peer handshake.

### Wallet, mining, and pool integration

Point a wallet at the Numista daemon's JSON-RPC port (`48081` by default):

```sh
monero-wallet-cli --daemon-address 127.0.0.1:48081
```

For CPU solo mining, open the daemon console and run:

```text
start_mining <S-address> <threads>
```

The daemon command also accepts `auto` for the thread count. Its RPC mining
control is `/start_mining`. L1 pool deployments can integrate with the
CryptoNote/Monero daemon mining interface; this repository does **not** ship a
standalone L1 Stratum server. Pool compatibility depends on the external pool
software and its configuration. The separate L2 prover Stratum endpoint is
experimental and is not an L1 mining endpoint.

For daemon and wallet RPC details, see the
[game developer guide](gamedev.md).

## Layer 1 Hardfork v2 — NFT, anchor, and bridge-exit extensions

The C++ implementation and patch artifact are documented in
[`docs/PROTOCOL_SPEC_V2.md`](docs/PROTOCOL_SPEC_V2.md) and
[`docs/hardfork-v2-l1-protocol.patch`](docs/hardfork-v2-l1-protocol.patch).
The current branch contains v2 code, but the patch file is a historical patch
artifact: do not apply it over the already-modified tree without reviewing its
base and contents.

The v2 transaction-extra tags and their intended rules are:

| Tag | Purpose |
|---|---|
| `TX_EXTRA_TAG_NFT_COLLECTION` | Register a collection and its creator, mint authority, royalty settings, and supply rules. |
| `TX_EXTRA_TAG_NFT_MINT` | Validate authority and sequential serials; reject duplicate mint IDs and enforce collection supply limits. |
| `TX_EXTRA_TAG_NFT_TRANSFER` | Require the current owner's signature and the expected sequence to prevent replay/double-spend; track provenance and accrued royalty. |
| `TX_EXTRA_TAG_L2_STATE_ROOT` | Link an L2 epoch/slot and Merkle state root to the prior root, signed by the anchor authority. |
| `TX_EXTRA_TAG_BRIDGE_EXIT` | Record a unique exit ID and link an exit to an already anchored L2 epoch. |

The L2 validator attestations and checkpoint proof are L2-side consensus
operations; the L1 anchor tag does not make L1 independently verify a
validator/prover quorum. The first anchor registers its authority
trust-on-first-use, and subsequent anchors are linked to that authority and
prior root. The RingCT payout accompanying a bridge exit is not itself
verifiable by L1 consensus. L1 RingCT amounts are hidden, so L1 NFT royalty
accrual is tracked but royalty payment cannot be consensus-enforced there.

**Activation boundary:** `HF_V2_NFT_LAYER` is v18 in the v2 work. Its fork
configuration is for testnet/stagenet. The production profile currently
specifies the existing v17 asset fork; full v2 production activation remains
upcoming. The v2 RPC additions are experimental and require a compatible
testnet daemon with v2 active:

- Daemon: `get_nft_mint`, `get_nfts_by_owner`, `get_collection_stats`,
  `get_l2_anchor`, `get_bridge_exit`.
- Wallet: `create_collection`, `mint_nft`, `transfer_nft`, `burn_nft`,
  `l2_anchor_state_root`, `l2_bridge_exit`.

The L1 NFT bridge does not add a dedicated deposit transaction-extra tag:
deposits use payment-ID integrated addresses. See the protocol spec's
limitations before deploying or relying on these methods.

## Layer 2 — Solana-style execution runtime

The implementation is in [`server/l2-solana/`](server/l2-solana/). It is a
dependency-free Node.js prototype using the built-in SQLite API (Node.js
`>=22.13`), with JSON-RPC, REST, and WebSocket services.

### Accounts, programs, state, and game execution

- **Accounts and signatures:** Public ed25519 addresses use the `numL2_`
  prefix. The runtime supports Program Derived Addresses (PDAs).
- **State commitment:** SQLite-backed key/value state is committed with
  SHA-256 Merkle roots. The L2 account/program state and the separate
  Worldtycoon game-state database are combined into the committed root; this
  implementation computes Merkle roots from stored state and is not an
  incremental Merkle-trie database.
- **Native programs:** `System`, `Token`, `MetaplexNft`, `Stake`, `Bridge`, and
  `Worldtycoon`. The token program includes `L2-NUM`, `sNUM`, `gNUM`, and custom
  mints.
- **NFTs:** Programmable collections, metadata URIs, mint authority and
  provenance checks, and atomic swaps. Creator royalties are configurable per
  collection: the test suite exercises a 10% collection, while the built-in
  Worldtycoon collection defaults to 5%. The code does not impose a universal
  10% royalty on every collection or swap.
- **Worldtycoon fast mode:** `/api/l2/game/*` endpoints accept the L2 game
  actions. Existing `/api/*` game routes can be mapped to L2 with
  `X-Game-Layer: l2`; without the header, existing L1/game routes are
  unaffected. The game state is separately persisted and included in the L2
  state root.

### Hybrid PoS and checkpoint proving

- **Slots:** The default slot interval is **1,000 ms** (about one second); an
  epoch defaults to 32 slots.
- **PoS validators:** The runtime supports `stake_deposit`, `stake_delegate`,
  `stake_unstake`, and `stake_withdraw`. Leaders are stake-weighted, and
  unstaking has a two-epoch cooldown. Checkpoint attestations use a configured
  two-thirds active-stake threshold when validators exist; bootstrap
  checkpoints can finalize on proof-of-work alone.
- **Checkpoint provers:** The JSON-lines Stratum endpoint is
  `stratum+tcp://0.0.0.0:3335`. It accepts `mining.subscribe`,
  `mining.authorize`, and KawPow `mining.submit` messages. A pinned native
  verifier recomputes KawPow light-cache work and checks the miner's mix hash;
  the GPU hashing itself is performed by an external miner. The native
  `node-powhash` verifier currently supports Linux and macOS, and needs a C++
  build toolchain. Reference vectors and Stratum share verification are tested,
  but physical GPU miner compatibility is not yet verified. Checkpoint rewards
  and Proof-of-GPU-Work NFT drops remain prototype behavior.
- **Rewards:** By default, the genesis/admin treasury receives **10 L2-NUM per
  produced slot** as unbacked emission. Checkpoint fees are split 50/50 between
  PoS and PoW by default; the checkpoint sealer also receives a configured
  5 L2-NUM seal bonus. These settings are configurable.

### Two-way L1 privacy ↔ L2 transparency bridge

- **L1 to L2:** A user requests an L1 integrated address with a payment ID
  associated with their `numL2_` address, then makes a shielded L1 payment.
  After the configured L1 confirmations, the bridge credits transparent
  L2-NUM 1:1.
- **L2 to L1:** The user burns L2-NUM and specifies a fresh L1 destination.
  Payout is delayed until the L2 epoch is anchored on L1 and is sent as an L1
  RingCT transaction.
- **Backing limit:** Cumulative L2 withdrawals are capped at confirmed L1
  bridge deposits (`withdrawn + amount <= deposited`). Unbacked admin rewards
  and optional faucet/emission credits cannot increase the L1-backed withdrawal
  allowance.

This is prototype bridge plumbing, not production custody. The L1 anchor
authority is trust-on-first-use, the RPC bridge client has not been validated
against a production daemon, and the L1 exit tag does not prove the RingCT
payout amount to consensus.

### L2 JSON-RPC and service endpoints

The JSON-RPC 2.0 endpoint is `POST /` on port `58899`; WebSocket slot
subscriptions use `/ws` on the same port. Implemented JSON-RPC methods are:

`getHealth`, `getSlot`, `getBlockHeight`, `getEpochInfo`,
`getLatestBlockhash`, `getBlock`, `getBalance`, `getAccountInfo`,
`getTokenAccountsByOwner`, `getTransaction`, `sendTransaction`,
`getVoteAccounts`, `getStateRoot`, `getNft`, and `requestAirdrop`.

`requestAirdrop` is disabled unless `L2_FAUCET=true`; faucet funds are
unbacked. The REST API under `/api/l2/` includes status, blocks, transactions,
addresses, NFT collections, validators, provers, checkpoints, anchors, supply,
state proofs, and bridge status/deposit-address/exit/payout routes. Game routes
are under `/api/l2/game/`. See the implementation in
[`server/l2-solana/rpc.js`](server/l2-solana/rpc.js) for exact request and
response shapes.

### Frontend / game handoff contract

Copy this exact set into the Worldtycoon checkout:

```text
server/l2-solana/                    -> Worldtycoon/server/l2-solana/ (entire directory)
server/l2-solana/ui/l2-experiment.js -> Worldtycoon/src/l2-experiment.js
scripts/start-l2-testnet.sh
scripts/check-l2-testnet.mjs
scripts/stop-l2-testnet.sh
```

The UI module is nested at `server/l2-solana/ui/l2-experiment.js`; there is no
top-level `ui/l2-experiment.js`. The scripts are for the isolated local
testnet only, not for the public game frontend. Backend/service ports are
`58080` (L1 testnet P2P), `58081` (L1 testnet RPC), `58083` (L1 testnet
wallet-RPC), `58899` (L2 HTTP/JSON-RPC/REST/WebSocket), and `3335` (L2 GPU
Stratum). REST paths are under `/api/l2/*`; the full JSON-RPC method list is
above. JSON-RPC uses JSON-RPC 2.0 POSTs to `/`, for example
`{"jsonrpc":"2.0","id":1,"method":"getHealth","params":[]}` →
`{"jsonrpc":"2.0","id":1,"result":"ok"}`. WebSocket subscriptions use
`/ws`, `slotSubscribe`, and `slotNotification` events shaped as
`{"method":"slotNotification","params":{"slot":123,"epoch":3,"hash":"<block-hash>","txCount":1}}`.
Only game API requests should send `X-Game-Layer: l2`; it maps existing
`/api/<game-route>` calls to `/api/l2/game/<game-route>` without changing the
method, body, or query.

All transaction amounts are decimal atomic-unit strings. The common signed
write request is `POST /api/l2/tx?wait=1`:

```json
{
  "tx": {
    "feePayer": "<signer>",
    "recentBlockhash": "<recent-blockhash>",
    "instructions": [{"program":"<program>","type":"<instruction>","args":{}}],
    "signatures": {"<signer>":"<base64-ed25519-signature>"}
  }
}
```

Its response is
`{"signature":"<hash>","result":{"hash":"<hash>","err":null,"fee":"<atomic>","events":[...],"slot":<number>,"blockHash":"<hash>","tx":{...}}}`.
Check `result.err`; do not treat transaction inclusion alone as success.

| Integration | Request JSON/arguments | Response / behavior |
|---|---|---|
| L1 → L2 deposit | `GET /api/l2/bridge/deposit-address?address=<numL2_address>` | `{"paymentId":"<16-lowercase-hex>","l1Address":"<integrated-L1-address>"}`. Pay that L1 address; after confirmations the bridge credits L2 1:1. |
| L2 → L1 private withdrawal | Instruction `{"program":"Bridge","type":"bridge_withdraw","args":{"from":"<owner>","amount":"<atomic>","l1Address":"<fresh-L1-address>","nonce":1}}` | Receipt event `{"type":"bridge_exit","exitId":"<id>","amount":"<atomic>","epoch":<number>}`. Rejected if `withdrawn + amount > deposited`; payout waits for the epoch's L1 anchor. |
| PoS | `Stake/stake_deposit`: `{validator,amount,commissionBps}`; `stake_delegate`: `{delegator,validator,amount}`; `stake_unstake`: same plus `amount`; `stake_withdraw`: `{delegator,validator}` | Success receipt events: `stake_deposit` / `stake_delegate` include validator and amount; `stake_unstake` includes `availableEpoch`; `stake_withdraw` includes amount. Validator self-stake minimum is 1 L2-NUM; unstake cooldown is two epochs. |
| NFT collection / mint / swap | `MetaplexNft/createCollection` args `{creator,name,symbol,royaltyBps:1000,maxSupply,nonce}`; `mint` `{collectionId,serial,owner,metadataUri,attributes}`; `swap` `{mintId,seller,buyer,price}` | Creator/authority signs collection and mint; seller and buyer both sign swap. `royaltyBps:1000` is a 10% creator royalty, transferred atomically with the sale. Receipt events expose collection/mint IDs and `nft_transfer` price/royalty. |
| Fast L2 game action | `POST /api/l2/game/plots/buy` body `{"player":"<address>","payload":{"x":3,"y":4},"patch":[{"ns":"plots","id":"3:4","doc":{"x":3,"y":4,"level":1}}]}` | Game-authority relay response `{"signature":"<hash>","status":"finalized","err":null,"slot":<number>,"events":[...]}`. Existing `/api/plots/buy` plus `X-Game-Layer: l2` is routed to this L2 game API. |

Stratum workers connect to `stratum+tcp://<host>:3335` and exchange newline-
delimited JSON. Subscribe with
`{"id":1,"method":"mining.subscribe","params":["agent/1.0"]}` and authorize
with `{"id":2,"method":"mining.authorize","params":["numL2_<address>.worker","x"]}`.
The server returns the subscribe result
`[[["mining.notify","numl2"]],"<extranonce1>",8]`, replies `result:true` on
successful authorization, and sends `mining.set_target` with a 32-byte target
followed by KawPow `mining.notify` parameters
`[jobId,headerHash,seedHash,target,cleanJobs,height,bits]`. Submit shares as
`[worker,jobId,nonce,headerHash,mixHash]`; the server recomputes the light-cache
result at the advertised height and rejects invalid mix hashes or low-difficulty
shares. External GPU miners do the actual DAG hashing. Install the pinned
verifier before starting the node:

```sh
npm ci --prefix server/l2-solana
```

See
[`HANDOFF_TO_GAME_AGENT.md`](HANDOFF_TO_GAME_AGENT.md) for complete copy/paste
examples and all wire/response fields.

## Isolated L1 + L2 testnet quick start

The launcher is designed for an isolated **testnet**, and refuses to bind the
live production port range `48080`-`48083`. It starts the L1 testnet daemon and
L2 service, then runs a health check. A wallet-RPC bridge is optional and
requires an existing dedicated testnet wallet; without it, the L2 uses
`MockL1` and does not make real L1 deposit/withdrawal calls. Use a v2-capable
daemon/testnet configuration for real L1 anchoring.

| Testnet service | Port | Bind |
|---|---:|---|
| L1 fork-testnet P2P | `58080` | Testnet daemon |
| L1 daemon JSON-RPC | `58081` | `127.0.0.1` |
| L1 bridge wallet RPC | `58083` | `127.0.0.1` |
| L2 JSON-RPC, REST, WebSocket | `58899` | `127.0.0.1` |
| L2 GPU-prover Stratum | `3335` | `0.0.0.0` by default; restrict network access as appropriate |

These are separate from live Numista ports. The launcher refuses to start if
any of `48080`-`48083` or an experiment port is occupied; it never starts or
signals services on the production ports. Testnet data, L2 databases, keys,
logs, and PID files are stored under `~/.numstacoin-testnet/` by default; set
`NUMISTACOIN_TESTNET_DIR` to use another isolated directory.

Build the daemon and wallet RPC binaries in an isolated build directory:

```sh
mkdir build-exp
cd build-exp
cmake ..
make -j"$(nproc)" daemon simplewallet wallet_rpc_server
cd ..
```

The launcher checks the CMake Tools output
`build/ubuntu-24.04-ninja-release/bin/` first, then `build/Linux/release/bin/`,
`build/Release/bin/`, and `build/bin/` for the daemon. Set `MONEROD_BIN` or
`NUMISTAD_BIN` if its path differs. To enable wallet-RPC bridge calls, also set
`NUMISTA_WALLET_RPC_BIN` and `NUMISTA_TESTNET_WALLET_FILE` to an executable
wallet RPC and an existing disposable testnet wallet. Then start, check, test,
and stop the isolated testnet:

```sh
npm ci --prefix server/l2-solana
scripts/start-l2-testnet.sh
node scripts/check-l2-testnet.mjs
node server/l2-solana/test-solana-l2.mjs
scripts/stop-l2-testnet.sh
```

The E2E script uses in-memory SQLite databases, ephemeral test ports, and a
`MockL1`; it does not exercise a live production network. The current source
contains **14 named success groups**. The health check talks to the
testnet services and checks readiness/backing arithmetic; it does not create a
deposit, burn, exit, or L1 payout. Keep the generated testnet wallet password
and keys private.

## Roadmap

### Implemented in the repository

- Numista L1 production network profile, distinct from Monero mainnet.
- Numista 2 NUM/minute tail-emission floor after the existing emission curve
  reaches its tail.
- Layer 1 v2 NFT, L2-anchor, and bridge-exit C++ changes and patch artifact
  (experimental activation configuration only).
- Solana-style L2 runtime with transparent accounts, native programs, and
  ~1-second slots.
- Prototype hybrid PoS/checkpoint-PoW consensus and two-way bridge flows.
- Isolated testnet launcher, health check, and 14 named E2E success groups.

Implemented code is not equivalent to a production activation or operational
readiness sign-off. The operator runbook currently documents unresolved
production validation gates.

### Upcoming

- Full C++ Hardfork v2 activation and validation on the Numista production
  network.
- Physical GPU-miner compatibility tests, production mining economics, and
  operational hardening for the KawPow prover service.
- Production-grade bridge and validator/prover security review and operations.
- Public L2 mainnet launch.

## Build from source

The project uses CMake and the top-level Makefile. See the
[Monero build guide](https://github.com/monero-project/monero#compiling-monero-from-source)
for general dependencies and platform notes. A standard release build is:

```sh
make release
```

The repository's test build is:

```sh
make release-test
```

For L2 testnet prerequisites and commands, use the isolated quick start above.

## Code and licensing

Numista Coins is based on the Monero codebase and includes code originally
copyrighted by the Monero Project and the CryptoNote developers. See
[`LICENSE`](LICENSE) and the copyright notices in individual files for the
applicable terms and attributions.
