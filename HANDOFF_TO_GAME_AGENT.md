# Numista L1/L2 integration handoff for Worldtycoon

Branch: `exp/solana-l2-privacy-bridge`  
Status: experimental testnet only. Nothing here changes the live mainnet ports (`48080`-`48083`).

This note describes the files and interfaces that exist in this branch and gives a copy/paste path for integrating the L2 layer into Worldtycoon. The current repository does **not** contain the Worldtycoon frontend, so the checklist below describes the receiving-side changes rather than claiming they have already been applied.

## 1. Local testnet runner

Requires Node.js `>=22.13`, `curl`, and built Numista daemon and wallet-RPC binaries. The launcher finds `build/bin/monerod` and `build/bin/monero-wallet-rpc` by default; override with `NUMISTAD_BIN` and `NUMISTA_WALLET_RPC_BIN` if your binaries are elsewhere.

```sh
scripts/start-l2-testnet.sh
node server/l2-solana/test-solana-l2.mjs
scripts/stop-l2-testnet.sh
```

The runner uses `~/.numstacoin-testnet/` (or `NUMISTA_TESTNET_DATA_DIR`) for the L1 chain, bridge wallet, L2 databases, L2 keys, logs and PID files. It binds only these testnet ports:

| Service | Bind | Purpose |
|---|---:|---|
| Numista L1 P2P | `58080` | Testnet peers |
| Numista L1 daemon RPC | `127.0.0.1:58081` | L1 height and v2 anchor RPC |
| L1 bridge wallet RPC | `127.0.0.1:58083` | Integrated addresses and bridge wallet operations |
| L2 JSON-RPC, REST and WebSocket | `127.0.0.1:58899` | L2 node API |
| L2 Stratum | `0.0.0.0:3335` | GPU-prover share protocol |

The script checks that these ports are free and refuses to attach to an existing listener. The stop script signals only processes whose recorded PID still matches the launched executable. It never uses or signals ports `48080`-`48083`. The generated testnet bridge wallet password is stored in `~/.numstacoin-testnet/wallet-password` with owner-only permissions; keep the directory private.

Quick status check (also run automatically by the launcher):

```sh
node scripts/check-l2-testnet.mjs
```

The health check confirms the L1 testnet height and v2 `get_l2_anchor` RPC, L2 RPC health and 1-second recent slot timings, exactly `10 L2-NUM` in each sampled slot's admin reward event, bridge deposit-address generation, and bridge exit/payout API plus backing-state consistency. Exit payout is correctly reported as anchor-gated; the check does not create a deposit, burn, exit or L1 payout.

## 2. File map

### `server/l2-solana/`

| File | Responsibility |
|---|---|
| `server.js` | Process entry point. Creates the node, starts consensus and bridge polling, and logs ports/admin address. `L2_KEYS_FILE` may locate the keys file outside this source tree. |
| `node.js` | Assembles runtime, consensus, Stratum, bridge and HTTP server; creates persistent admin and bridge-authority keys; selects `MockL1` or `RpcL1Client` based on `L1_MODE`. |
| `config.js` | Port, slot, reward, fee, epoch, consensus and bridge defaults; refuses the live mainnet port range. |
| `runtime.js` | SQLite-backed L2 accounts, blocks, transactions, supply/emission tracking, state roots and native System/Token/NFT/Stake/Bridge programs. The Worldtycoon game state is a separate SQLite store included in the L2 state root. |
| `rpc.js` | JSON-RPC, REST, WebSocket and game API routing; implements `X-Game-Layer: l2` translation and optional static UI hosting. |
| `consensus.js` | Stake-weighted PoS slot leaders; epoch checkpoint queue, PoW seal, PoS attestation/finality, rewards, GPU-work NFT drops and optional L1 anchoring. |
| `bridge.js` | L1 deposits, L2 exits, NFT receipt mirroring and polling/payout orchestration. |
| `l1.js` | `MockL1` for deterministic tests and `RpcL1Client` for the Numista daemon/wallet-RPC interface. |
| `stratum.js` | JSON-lines Stratum TCP server for prover subscribe/authorize/share submission. |
| `pow.js` | Current checkpoint PoW hash and difficulty checks. **This is SHA-256d prototype work, not a production KawPow GPU implementation.** |
| `tx.js` | Signed transaction and instruction construction helpers (`buildTx`, `ix`). |
| `crypto.js` | Ed25519 `numL2_` addresses/signatures, deterministic encoding, PDA derivation and Merkle helpers. |
| `game.js` | Worldtycoon game action/document program and query helpers. |
| `test-solana-l2.mjs` | End-to-end tests with in-memory SQLite, ephemeral ports and `MockL1`; covers slots/rewards, game routing, staking, NFTs/royalties, bridge and Stratum. |
| `package.json` | ES module package metadata and `start`/`test` scripts; no third-party package dependencies. |
| `.gitignore` | Ignores L2 runtime SQLite data. |
| `ui/index.html` | Standalone page for the experimental L2 panel. |
| `ui/l2-experiment.js` | `mountL2Experiment(root, env, options)` UI module with layer switcher, explorer, staking, provers, NFT and bridge panels. It is physically at `server/l2-solana/ui/l2-experiment.js` in this repository; there is no top-level `ui/l2-experiment.js`. |

### Protocol and top-level scripts

| File | Responsibility |
|---|---|
| `docs/PROTOCOL_SPEC_V2.md` | L1 v2 NFT/anchor/bridge protocol, activation and limitations; also describes the L2 prototype. |
| `docs/hardfork-v2-l1-protocol.patch` | C++ patch representation of L1 NFT, L2 anchor and bridge-exit changes. On this branch, inspect before applying: it is a patch artifact, not an instruction to apply it over already-present changes. |
| `scripts/start-l2-testnet.sh` | Starts isolated testnet daemon, local bridge wallet RPC and L2 node; invokes health check. |
| `scripts/stop-l2-testnet.sh` | Stops only processes recorded by the launcher. |
| `scripts/check-l2-testnet.mjs` | Read-only health checks, except for requesting/caching a bridge integrated deposit address for the persistent L2 admin key. It performs no transfer or withdrawal. |

## 3. Ports, RPC and routing contract

### L2 JSON-RPC

Send JSON-RPC 2.0 POST requests to `http://127.0.0.1:58899/`. Implemented methods:

| Method | Parameters | Result |
|---|---|---|
| `getHealth` | none | `"ok"` |
| `getSlot`, `getBlockHeight` | none | Current slot/height |
| `getEpochInfo` | none | Epoch, slot index, slots per epoch and absolute slot |
| `getLatestBlockhash` | none | Current blockhash and slot |
| `getBlock` | `[slot]` | Block or null |
| `getBalance` | `[address]` | `{value}` in atomic units |
| `getAccountInfo` | `[address]` | Account state |
| `getTokenAccountsByOwner` | `[address]` | Token-account view |
| `getTransaction` | `[signature]` | Transaction receipt or null |
| `sendTransaction` | `[signedTransaction]` | Submitted signature |
| `getVoteAccounts` | none | `{current: validators}` |
| `getStateRoot` | none | Merkle state root |
| `getNft` | `[mintId]` | NFT record or null |
| `requestAirdrop` | `[address, amount]` | Disabled unless `L2_FAUCET=true`; faucet funds are unbacked |

The L2 WebSocket shares port `58899` at `/ws`. Send `{"jsonrpc":"2.0","id":1,"method":"slotSubscribe","params":[]}`; the server acknowledges with `result: 1`, then emits `slotNotification` messages containing slot, epoch, block hash and transaction count. The current implementation is a minimal WebSocket implementation; use a reverse proxy only if it preserves WebSocket upgrades.

### REST and game routes

All REST routes use `/api/l2/`. JSON is returned for GETs; write routes accept JSON POST bodies.

| Route | Methods | Purpose |
|---|---|---|
| `/health` | GET | Basic L2 health and slot |
| `/api/l2/status` | GET | Slot/epoch, timing, state root, validator/mempool/anchor status and ports |
| `/api/l2/blocks?limit=&before=`; `/block/:slot`; `/tx/:signature` | GET | Block/transaction explorer |
| `/api/l2/address/:address` | GET | Account and delegations; `/nfts` and `/txs` suffixes list owned NFTs and recent transactions |
| `/api/l2/nft/:mintId`; `/collections`; `/collection/:id` | GET | NFT/collection data |
| `/api/l2/validators`; `/provers`; `/checkpoints`; `/anchors` | GET | Consensus/prover information |
| `/api/l2/supply`; `/blockhash`; `/state-proof?key=` | GET | Supply/bridge totals, latest blockhash and account proof |
| `/api/l2/bridge/status`; `/bridge/deposit-address?address=numL2_…`; `/bridge/exits`; `/bridge/payouts` | GET | Bridge status, deposit-address allocation and exit/payout history |
| `/api/l2/tx[?wait=1]` | POST | Submit a signed transaction (`{"tx": ...}` or raw transaction); optional wait for receipt |
| `/api/l2/airdrop` | POST | Dev faucet, disabled unless explicitly enabled |
| `/api/l2/consensus/attest` | POST | Submit validator checkpoint attestation |
| `/api/l2/bridge/poll` | POST | Manually poll bridge (state-changing; do not expose as a public unauthenticated route) |
| `/api/l2/game/players`; `/player/:address`; `/namespaces`; `/docs/:namespace[/:id]`; `/actions/:address` | GET | Worldtycoon game read API |
| `/api/l2/game/register`; `/mint-nft`; or `/:gameAction` | POST | Game-authority-relayed actions or player-signed `{"tx":...}` |

The API also accepts existing game paths carrying `X-Game-Layer: l2`. The middleware lowercases and checks the header, then rewrites `/api/<suffix>` to `/api/l2/game/<suffix>` unless the request is already under `/api/l2/`. It preserves HTTP method, body, and query string. With no header, the existing L1/game API path is untouched. The test server allows permissive CORS; deploy behind the game's existing trusted same-origin API/proxy rather than exposing the experimental server directly.

### L1 and wallet RPC

The daemon RPC is `http://127.0.0.1:58081/json_rpc`; the wallet RPC is `http://127.0.0.1:58083/json_rpc`. The L2 RPC client uses daemon `get_block_count`, `get_l2_anchor`, `get_nft_mint`, `get_nfts_by_owner` and wallet `make_integrated_address`, `get_transfers`, `l2_anchor_state_root`, `l2_bridge_exit`, `transfer_nft`. The running L1 binaries must include the v2 protocol RPC changes and have v2 active at the selected testnet fork height.

## 4. Tokenomics, staking, provers and bridge

* **Cadence/reward:** default is one L2 slot per 1000 ms, 32 slots per epoch. The admin/genesis treasury gets `10 L2-NUM` (= `10_000_000_000_000` atomic units at 12 decimals) in every produced slot. This is tracked as unbacked emission. `epochEmission` defaults to zero; fees are pooled and divided between PoS and PoW using the default 50/50 split. The checkpoint sealer also receives the configured 5 L2-NUM seal bonus.
* **Backing cap:** deposits credit L2 1:1 after L1 confirmation and increase `deposited`. Withdrawals burn L2 and are accepted only when cumulative `withdrawn + amount <= deposited`; unbacked admin/faucet/emission balances therefore cannot increase the protocol-wide L1-backed withdrawal limit. A pending exit is paid only once its L2 epoch has an L1 anchor. The health check verifies routes and backing arithmetic, not that an anchor or funded vault exists.
* **PoS:** validator self-stake minimum is 1 L2-NUM; stake-weighted leaders produce slots. Delegations and unstaking are supported; unstake withdrawal has a two-epoch cooldown. Checkpoint finality requires the configured 2/3 active-stake threshold when validators exist. Bootstrap checkpoints can finalize on PoW alone.
* **GPU checkpoint prover:** the Stratum TCP server binds `0.0.0.0:3335` (logged as `stratum+tcp://0.0.0.0:3335`). A miner on the same host may use that address; a remote miner must replace `0.0.0.0` with the server's reachable hostname/IP. It subscribes with `mining.subscribe`, authorizes as `numL2_<address>.worker`, and submits `mining.submit` with job ID and nonce hex. The current SHA-256d `pow.js` is explicitly a prototype; real GPU miners/KawPow are not supported by this implementation yet.
* **NFTs:** collection `royaltyBps` is basis points; `1000` is 10%. Create a collection with `MetaplexNft/createCollection`, mint with `MetaplexNft/mint` (the mint authority signs and serial must equal the current minted count), and perform sales with `MetaplexNft/swap`. A swap requires both seller and buyer signatures and atomically transfers the NFT and price, crediting `price * royaltyBps / 10000` to the creator. The built-in Worldtycoon collection defaults to 5%, while the NFT protocol supports 10% or another configured rate.

Example instruction argument payloads (all amounts are decimal strings in atomic units):

```js
{ program: 'MetaplexNft', type: 'createCollection',
  args: { creator, name: 'Worldtycoon Items', symbol: 'WTY', royaltyBps: 1000, maxSupply: 0, nonce: 42 } }

{ program: 'MetaplexNft', type: 'mint',
  args: { collectionId, serial: 0, owner, metadataUri: 'https://…',
          attributes: { itemId: 'plot-skin-1' } } }

{ program: 'MetaplexNft', type: 'swap',
  args: { mintId, seller, buyer, price: '2500000000000' } } // 2.5 L2-NUM
```

Sign these instructions into a transaction using `server/l2-solana/tx.js` (`ix` and `buildTx`) and submit to `POST /api/l2/tx`. Do not send unsigned instruction objects to the transaction endpoint. NFT bridging is a lock-and-receipt prototype and should not be treated as production custody.

## 5. Worldtycoon copy/paste integration checklist

### Exact files to copy

For the L2 backend, copy the complete `server/l2-solana/` directory, including
its `ui/`, `package.json`, and all runtime modules, into
`Worldtycoon/server/l2-solana/`. The experiment panel is specifically
`server/l2-solana/ui/l2-experiment.js`; copy that module to the frontend source
location used by the import below. The standalone `ui/index.html` is optional
and is not needed to mount the panel in Worldtycoon's existing UI.

Exact source-to-destination file list:

```text
server/l2-solana/                    -> Worldtycoon/server/l2-solana/ (entire directory)
server/l2-solana/ui/l2-experiment.js -> Worldtycoon/src/l2-experiment.js
scripts/start-l2-testnet.sh          -> scripts/start-l2-testnet.sh
scripts/check-l2-testnet.mjs         -> scripts/check-l2-testnet.mjs
scripts/stop-l2-testnet.sh           -> scripts/stop-l2-testnet.sh
```

The three `scripts/` files are only for running this repository's isolated
local testnet, not frontend runtime dependencies. Run them from the Numista
checkout; do not expose them from the public game frontend. There is no
top-level `ui/l2-experiment.js` in this repository.

1. Copy the complete `server/l2-solana/` directory into `Worldtycoon/server/l2-solana/`, preserving the files and `package.json`. Run Node `>=22.13`; no third-party npm install is required. Keep its SQLite files and key file outside a source checkout in deployment.
2. In Worldtycoon server startup, launch `node server/l2-solana/server.js` as a separately supervised service. Set `L2_RPC_PORT=58899`, `L2_STRATUM_PORT=3335`, `L2_KEYS_FILE` and `L2_DB_PATH`/`L2_GAME_DB_PATH` to persistent deployment paths. Set `L1_MODE=rpc`, `L1_RPC_URL` and `L1_WALLET_RPC_URL` only when a configured L1 testnet and bridge wallet are available; otherwise the node uses its in-process mock L1. Do not copy the repository's testnet wallet credentials into a game deployment.
3. Keep the L2 service private behind the Worldtycoon backend/reverse proxy. Proxy `POST /` and `/api/l2/*` to L2 HTTP port `58899`, and `/ws` with WebSocket upgrades. Keep Stratum `3335` reachable only to intended prover clients. Do not expose `/api/l2/bridge/poll` or the wallet RPC publicly.
4. Copy `server/l2-solana/ui/l2-experiment.js` into the World's frontend source (for example `Worldtycoon/src/l2-experiment.js`) and mount it in the existing top bar only behind the Vite flag:

   ```js
   import { mountL2Experiment } from './l2-experiment.js';

   const stopL2Panel = mountL2Experiment(
     document.querySelector('#game-layer-panel'),
     import.meta.env,
     { base: import.meta.env.VITE_L2_RPC_BASE ?? '' },
   );
   ```

   Define `VITE_ENABLE_L2_EXPERIMENT=true` only in the experimental build. `VITE_L2_RPC_BASE` should be the same-origin proxy prefix (often empty), not a wallet URL. The function returns `null` when the flag is off and a cleanup function when mounted.
5. Add the two existing top-bar choices (`L1 Privacy Mode`, `L2 Fast Solana Mode`) to the visible navigation design or use the controls rendered by `mountL2Experiment`. Its layer state is persisted in `localStorage` as `gameLayer`; switching dispatches `game-layer-changed` with `l1` or `l2`. Default is `l1`. Do not silently force L2 for users who have not selected it.
6. In Worldtycoon’s shared API client, merge the L2 layer header into existing request headers so every existing `/api/<game-route>` call keeps its method/body but is routed to the L2 game API only while L2 is selected:

   ```js
   function gameApiFetch(url, options = {}) {
     const layerHeaders = window.gameLayerHeaders?.() ?? {};
     return fetch(url, {
       ...options,
       headers: { ...layerHeaders, ...(options.headers ?? {}) },
     });
   }
   ```

   If the app uses `Headers` objects or `Request` instances, merge them with the app’s normal header utility rather than spreading them. Use this wrapper only for game API calls; leave wallet, authentication and L1 privacy requests on their existing paths.
7. Verify L1 calls have no `X-Game-Layer` header and L2-selected calls send exactly `X-Game-Layer: l2`. Test a read and a signed gameplay action against `/api/l2/game/*`; confirm the L2 data is isolated and owner checks still apply. Then run `node server/l2-solana/test-solana-l2.mjs` and the testnet health check with the L1 testnet services running.

## 6. Request and response examples

All amounts below are decimal strings in atomic units (`1 L2-NUM = 10^12`).
Transactions must be signed with the ed25519 keys required by their
instructions; unsigned instruction objects are not accepted by transaction
submission endpoints.

### Bridge deposit address and withdrawal

Request a unique integrated L1 address for a public L2 account:

```http
GET /api/l2/bridge/deposit-address?address=numL2_<base58-public-key>
```

Successful response:

```json
{"paymentId":"<8-byte-hex-payment-id>","l1Address":"<L1-integrated-address>"}
```

Send a shielded L1 payment to that integrated address. After the configured
confirmation threshold, the bridge credits the matching L2 account 1:1.

An L2 withdrawal is a signed Bridge instruction submitted as a transaction:

```json
{
  "tx": {
    "feePayer": "numL2_<sender>",
    "recentBlockhash": "<recent-blockhash>",
    "instructions": [{
      "program": "Bridge",
      "type": "bridge_withdraw",
      "args": {
        "from": "numL2_<sender>",
        "amount": "1000000000000",
        "l1Address": "<fresh-L1-stealth-address>",
        "nonce": 1
      }
    }],
    "signatures": {"numL2_<sender>":"<base64-ed25519-signature>"}
  }
}
```

POST it to `/api/l2/tx?wait=1`. The endpoint returns
`{"signature":"<transaction-signature>","result":<receipt-or-null>}`.
When included, the exact receipt fields are `hash`, `err`, `fee`, `events`,
`slot`, `blockHash`, and `tx`; success has `err: null`. The bridge exit event
is `{"type":"bridge_exit","exitId":"<exit-id>","amount":"<atomic-units>","epoch":<number>}`.
The instruction is rejected if the cumulative withdrawal exceeds
`deposited - withdrawn`; the transaction error is exposed as an error result.
An accepted exit remains pending until its L2 epoch is anchored on L1. The
bridge status response has this shape:

```json
{
  "deposited":"<atomic-units>",
  "withdrawn":"<atomic-units>",
  "backing":"<deposited-minus-withdrawn>",
  "pendingExits":0,
  "authority":"numL2_<bridge-authority>",
  "lastAnchoredEpoch":-1
}
```

### Staking instructions

Submit each instruction in a signed transaction to `POST /api/l2/tx`:

```json
{"program":"Stake","type":"stake_deposit","args":{"validator":"numL2_<validator>","amount":"1000000000000","commissionBps":1000}}
{"program":"Stake","type":"stake_delegate","args":{"delegator":"numL2_<delegator>","validator":"numL2_<validator>","amount":"1000000000000"}}
{"program":"Stake","type":"stake_unstake","args":{"delegator":"numL2_<delegator>","validator":"numL2_<validator>","amount":"1000000000000"}}
{"program":"Stake","type":"stake_withdraw","args":{"delegator":"numL2_<delegator>","validator":"numL2_<validator>"}}
```

The transaction envelope is the same as the bridge example, with each
instruction inside `tx.instructions`. The validator must sign its deposit;
the delegator signs delegation, unstaking, and withdrawal. Withdrawal only
succeeds after the two-epoch cooldown. Successful transaction receipts use
the same fields described above; their event objects are respectively
`{"type":"stake_deposit","validator":"<validator>","amount":"<atomic>"}`,
`{"type":"stake_delegate","validator":"<validator>","delegator":"<delegator>","amount":"<atomic>"}`,
`{"type":"stake_unstake","validator":"<validator>","availableEpoch":<number>}`, and
`{"type":"stake_withdraw","amount":"<atomic>"}`.

### GPU prover Stratum

Connect to `stratum+tcp://<reachable-host>:3335` (the server's bind address is
`0.0.0.0`, which is not a remote destination). Send one JSON object per line:

```json
{"id":1,"method":"mining.subscribe","params":["agent/1.0"]}
{"id":2,"method":"mining.authorize","params":["numL2_<prover>.worker","x"]}
{"id":3,"method":"mining.submit","params":["numL2_<prover>.worker","<job-id>","<nonce-hex>"]}
```

The exact subscribe reply is
`{"id":1,"result":[[["mining.notify","numl2"]],"extranonce",8],"error":null}`;
successful authorize and submit replies have `{"id":<request-id>,"result":true,"error":null}`.
For an active checkpoint the server sends
`{"id":null,"method":"mining.set_target","params":["<share-difficulty>"]}`
and `{"id":null,"method":"mining.notify","params":["<job-id>","<header>",<epoch>,"<seal-difficulty>","<algo>"]}`.
Rejected shares return `result:false` and an error tuple. Current proof
verification uses prototype SHA-256d, not KawPow.

### NFT collection, mint, and swap

These are instruction objects to put inside signed transactions; the
collection's `royaltyBps` field configures the royalty. `1000` means 10%:

```json
{"program":"MetaplexNft","type":"createCollection","args":{"creator":"numL2_<creator>","name":"Example","symbol":"EX","royaltyBps":1000,"maxSupply":0,"nonce":42}}
{"program":"MetaplexNft","type":"mint","args":{"collectionId":"<collection-id>","serial":0,"owner":"numL2_<owner>","metadataUri":"https://example.invalid/nft/0","attributes":{"itemId":"example-0"}}}
{"program":"MetaplexNft","type":"swap","args":{"mintId":"<mint-id>","seller":"numL2_<seller>","buyer":"numL2_<buyer>","price":"2500000000000"}}
```

Collection creation requires the creator signature; mint requires the
collection mint-authority signature and the next sequential serial; swap
requires both buyer and seller signatures. A swap atomically transfers the
price and NFT and credits the configured fraction to the creator. The built-in
Worldtycoon collection defaults to 5%, so configure `royaltyBps: 1000` on a
collection that should charge 10%. The signed transaction response uses the
receipt fields described in the bridge section; create and mint emit
`createCollection`/`mint` events (including the `collectionId`/`mintId`), and
swap emits `nft_transfer` with `mintId`, `to`, `price`, and `royalty`.

### Fast L2 game action and WebSocket event

An existing game API call can opt into L2 using the exact header
`X-Game-Layer: l2`; without it, the existing route is not rewritten:

```http
POST /api/plots/buy
X-Game-Layer: l2
Content-Type: application/json
```

```json
{
  "player":"numL2_<player>",
  "payload":{"x":3,"y":4},
  "patch":[{"ns":"plots","id":"3:4","doc":{"x":3,"y":4,"level":1}}]
}
```

The route maps to `/api/l2/game/plots/buy`. A successful waited/relayed
response is:

```json
{"signature":"<transaction-signature>","status":"finalized","err":null,"slot":123,"events":[{"game":true,"type":"game_action","player":"numL2_<player>","action":"plots/buy","seq":1}]}
```

For slot notifications, connect to `ws://<host>:58899/ws`, send
`{"jsonrpc":"2.0","id":1,"method":"slotSubscribe","params":[]}`, and expect
the subscription acknowledgement `{"jsonrpc":"2.0","id":1,"result":1}` followed
by events shaped like:

```json
{"method":"slotNotification","params":{"slot":123,"epoch":3,"hash":"<block-hash>","txCount":1}}
```

