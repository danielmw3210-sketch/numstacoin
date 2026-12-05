# Worldtycoon Game-Agent Handoff: Numista L1 + Solana-Style L2

This handoff descriFind the exact code that prints "testing the seeldtrt network" (or runs the startup network check) and inspect why it hangs silently with no further output. Fix the root cause so the Windows build works cleanly in testnet/mock-L1 mode:
1. Ensure the startup check uses a valid testnet/mock-L1 endpoint (never mainnet) and starts or connects to the mock L1 properly.
2. Add an explicit connection timeout and clear error logging (including the target RPC URL and failure reason) so it never hangs silently.
3. Run the test suite (npm test and npm run l2:test) to verify the fix, commit and push the change, and rebuild the testnet-only release artifacts.
bes the experimental stac k on `exp/solana-l2-privacy-bridge`. It provides a backend adapter and a standalone optional panel; it does **not** implement or replace Worldtycoon's gameplay rules or existing screens. Worldtycoon owns those rules and passes deterministic state patches to the L2 game API.

## 1. Start the isolated testnet

Requirements: Node.js 22.13+ (uses built-in `node:sqlite`), a built experimental `monerod` (the CMake target is `daemon`, with output name `monerod`), and optionally `monero-wallet-rpc` plus a dedicated testnet wallet. The v2 testnet activation default is height 2,000,000; for a fresh local test chain, build the testnet daemon with `HF_V2_NFT_LAYER_TESTNET_HEIGHT=1` so the experimental hardfork activates immediately.

```bash
# From the Numista repo. Override MONEROD_BIN if your build output differs.
npm ci --prefix server/l2-solana
MONEROD_BIN="$PWD/build/Linux/release/bin/monerod" scripts/start-l2-testnet.sh
node scripts/check-l2-testnet.mjs
node scripts/check-l2-testnet.mjs --require-hf-v2
node server/l2-solana/test-solana-l2.mjs
scripts/stop-l2-testnet.sh
```

For a clean build with immediate testnet activation, configure a separate build directory with `-DCMAKE_CXX_FLAGS=-DHF_V2_NFT_LAYER_TESTNET_HEIGHT=1` and build the daemon target `daemon` there; set `MONEROD_BIN` to the resulting `monerod` binary. `NUMISTAD_BIN` is also accepted as a compatibility alias. Use that binary only with the isolated testnet data directory and ports below.

The launcher uses `~/.numstacoin-testnet` (or `NUMISTACOIN_TESTNET_DIR`) for the L1 data, L2 databases, admin/bridge keys, PID files, and logs. It binds L1 RPC and P2P to loopback and refuses if ports `48080–48083` are listening or any configured experiment port is occupied. It never uses the production data directory. Logs/PIDs are in `$NUMISTACOIN_TESTNET_DIR/run/`.

To enable wallet-RPC bridge calls, provide a **pre-created dedicated testnet** wallet:

```bash
MONEROD_BIN="$PWD/build/Linux/release/bin/monerod" \
NUMISTA_WALLET_RPC_BIN="/path/to/monero-wallet-rpc" \
NUMISTA_TESTNET_WALLET_FILE="$HOME/.numstacoin-testnet/bridge-vault" \
scripts/start-l2-testnet.sh
node scripts/check-l2-testnet.mjs --require-wallet-rpc
```

Wallet RPC is loopback-only on `58083`, with an empty password for this experimental setup. Use only a disposable testnet wallet; never point this at a production wallet. If wallet-RPC inputs are omitted, the L2 starts in in-process `MockL1` mode, and real L1 deposit/withdrawal calls are not made. Configure `L1_VAULT_PUBKEY` when using L1 NFT custody. Startup requires an already-built daemon; it does not compile C++.

| Service | Bind | Purpose |
|---|---:|---|
| Numista L1 testnet P2P | `127.0.0.1:58080` | isolated `--testnet` daemon |
| Numista L1 testnet RPC | `127.0.0.1:58081` | daemon JSON-RPC |
| Testnet wallet RPC | `127.0.0.1:58083` | optional bridge-vault wallet |
| L2 JSON-RPC, REST, WS | `127.0.0.1:58899` | account/program RPC and explorer |
| L2 GPU prover Stratum | `0.0.0.0:3335` | JSON-lines Stratum prototype |

`check-l2-testnet.mjs` verifies L1 block height, L2 health, advancing slots (unless `--quick`), 1000 ms configured cadence, latest-block admin reward, bridge status/deposit-address/exit APIs, and service ports. `--require-hf-v2` additionally asserts the L1 RPC reports hardfork version 18. Wallet-RPC is warned as optional unless `--require-wallet-rpc` is passed.

## 2. File map

### `server/l2-solana/`

| File | Responsibility |
|---|---|
| `config.js` | Safe experiment defaults and production-port guard; 1-second slots, 10 NUM admin reward, RPC/Stratum ports, epoch and consensus parameters. |
| `server.js` | Production-like experimental process entrypoint; persistent keys/db under configured testnet data directory, starts consensus and bridge polling. |
| `node.js` | Creates Runtime, L1 client/mock, consensus, Stratum, bridge and HTTP/WS RPC server. |
| `runtime.js` | SQLite-backed account/game state, slots, receipts, token/NFT/stake/bridge programs and state Merkle root. |
| `crypto.js` | Ed25519 keys/signatures, `numL2_` addresses, base58, PDA derivation, canonical encoding, Merkle proofs and hashes. |
| `tx.js` | `ix()` instruction helper and signed transaction construction. |
| `consensus.js` | Stake-weighted PoS leaders, checkpoint scheduling, GPU PoW sealing, validator attestations, rewards/NFT drops and L1 anchoring. |
| `pow.js` | Pinned native KawPow light-cache verification, seed hashes, target conversion, and mix-hash validation. |
| `stratum.js` | TCP JSON-lines KawPow Stratum `mining.subscribe`, `mining.authorize`, `mining.submit`; miner/prover stats. |
| `bridge.js` | Payment-ID deposit address mapping, confirmation-based credit, anchored exit payouts, L1 NFT receipt prototype. |
| `l1.js` | `MockL1` for tests and `RpcL1Client` for daemon/wallet-RPC calls. |
| `game.js` | Rules-agnostic game action/document query helpers and patch ownership validation. |
| `rpc.js` | Solana-style JSON-RPC, REST, WebSocket, static panel and `X-Game-Layer` routing middleware. |
| `test-solana-l2.mjs` | End-to-end mock-L1 test for deposits/withdrawals, PoS/PoW, royalties, game API, state roots and RPC. |
| `package.json` | ESM package scripts (`start`, `test`), Node requirement, and pinned KawPow verifier dependencies. |
| `.gitignore` | Excludes generated `data/`, SQLite database files, and installed `node_modules/`. |
| `ui/index.html` | Standalone preview page for the experiment panel. |
| `ui/l2-experiment.js` | Feature-gated layer switcher, explorer, staking, prover, NFT and bridge panels. |

Additional protocol references: [`docs/PROTOCOL_SPEC_V2.md`](docs/PROTOCOL_SPEC_V2.md), [`docs/hardfork-v2-l1-protocol.patch`](docs/hardfork-v2-l1-protocol.patch) (also mirrored as `docs/hardfork-v2-l1-anchor.patch`).

## 3. RPC, REST, WS and game contract

Base URLs use `http://127.0.0.1:58899` by default. L2 values are atomic integer strings (12 decimals) unless identified as slots/counts.

### JSON-RPC — `POST /`

Request: `{"jsonrpc":"2.0","id":1,"method":"getSlot","params":[]}`.

Methods: `getHealth`, `getSlot`, `getBlockHeight`, `getEpochInfo`, `getLatestBlockhash`, `getBlock(slot)`, `getBalance(address)`, `getAccountInfo(address)`, `getTokenAccountsByOwner(address)`, `getTransaction(signature)`, `sendTransaction(tx)`, `getVoteAccounts`, `getStateRoot`, `getNft(mintId)`, and `requestAirdrop(address, atomicAmount)` (only when the dev faucet is enabled).

### REST

* `GET /health`
* `GET /api/l2/status`
* `GET /api/l2/blocks?limit=20[&before=slot]`, `GET /api/l2/block/:slot`
* `GET /api/l2/tx/:signature`
* `GET /api/l2/address/:address`, `/api/l2/address/:address/nfts`, `/api/l2/address/:address/txs`
* `GET /api/l2/nft/:mintId`, `/api/l2/collections`, `/api/l2/collection/:collectionId`
* `GET /api/l2/validators`, `/api/l2/provers`, `/api/l2/checkpoints`, `/api/l2/anchors`
* `GET /api/l2/supply`, `/api/l2/blockhash`, `/api/l2/state-proof?key=...`
* `GET /api/l2/bridge/status`, `/api/l2/bridge/deposit-address?address=numL2_...`, `/api/l2/bridge/exits`, `/api/l2/bridge/payouts`
* `POST /api/l2/tx[?wait=1]` with `{tx: signedTransaction}` (or the transaction body directly)
* `POST /api/l2/consensus/attest` with `{validator, epoch, signature}`
* `POST /api/l2/bridge/poll` to ask the bridge worker to poll immediately
* `POST /api/l2/airdrop` only when `L2_FAUCET=true`

Game routes:

* `POST /api/l2/game/register` with `{player,name}`
* `POST /api/l2/game/mint-nft` with `{owner,name,metadataUri,attributes}`
* `POST /api/l2/game/<game-action>` with `{player,payload,patch}`; `<game-action>` is the Worldtycoon action name, e.g. `plots/buy` or `guilds/create`.
* `GET /api/l2/game/players`, `/player/:address`, `/namespaces`, `/docs/:namespace[?owner=...]`, `/docs/:namespace/:id`, `/actions/:address`.

An action patch is an array of `{ns, id, doc}` records; `doc: null` deletes. The caller must pass the game’s validated resulting documents. The L2 backend records the action and commits the patch; it does not know whether a plot purchase, harvest, guild action, etc. is valid gameplay. Namespace ownership checks prevent another player from patching a document they do not own. Keep the L2 API behind the game's own authentication/authorization layer: the prototype relay endpoint is not a replacement for production authorization.

The routing middleware recognizes `X-Game-Layer: l2` on existing `/api/...` URLs (except `/api/l2/...`) and rewrites them to `/api/l2/game/...`. Example:

```js
await fetch('/api/plots/buy', {
  method: 'POST',
  headers: { 'content-type': 'application/json', ...window.gameLayerHeaders?.() },
  body: JSON.stringify({ player, payload, patch }),
});
```

### WebSocket

Connect to `ws://127.0.0.1:58899/ws`; send `{"jsonrpc":"2.0","id":1,"method":"slotSubscribe"}`. Server acknowledges with `{"jsonrpc":"2.0","id":1,"result":1}` and sends notifications shaped like `{"method":"slotNotification","params":{"slot":N,"epoch":N,"hash":"...","txCount":N}}`. Prototype broadcasts slot notifications to connected clients.

### Frontend feature gate

Import `mountL2Experiment` from `server/l2-solana/ui/l2-experiment.js` and mount it only when the Vite env is true:

```js
import { mountL2Experiment } from '../server/l2-solana/ui/l2-experiment.js';

if (import.meta.env.VITE_ENABLE_L2_EXPERIMENT === 'true') {
  const disposeL2 = mountL2Experiment(document.querySelector('#l2-experiment'), import.meta.env);
  // Call disposeL2?.() when the view is destroyed.
}
```

The component returns `null` when disabled; it does not replace existing screens. It stores `gameLayer` in local storage and emits `game-layer-changed` with `l1` or `l2`. The app must integrate that value into its API client (only set `X-Game-Layer: l2` in L2 mode) and switch its displayed mode label. Do not send the L2 header in classic L1 Privacy Mode.

## 4. Tokenomics, consensus, NFT and bridge payloads

* Slots are configured at 1000 ms. The admin is the persistent genesis treasury address shown by the L2 server; every slot credits `10 * 10^12` atomic units (10 L2-NUM). This is unbacked issuance. The testnet health check confirms the latest block has the reward event.
* User L1 deposits are credited 1:1 only after the configured confirmation count. Withdrawals burn L2-NUM, require a completed L1 anchor for their epoch, and are capped by bridge backing (`deposited - withdrawn`). Admin, GPU bonus and faucet issuance cannot create L1 withdrawal backing. Use the actual L1 wallet bridge only with a dedicated testnet wallet; mock mode is for tests.
* PoS validators use `Stake` instructions `stake_deposit`, `stake_delegate`, `stake_unstake`, `stake_withdraw`; active stake determines leader weight and attestations must meet the configured quorum. Delegated unstake has an epoch cooldown.
* External KawPow GPU miners connect to `stratum+tcp://HOST:3335`, authorize as `numL2_<address>.worker`, and submit `[worker,jobId,nonce,headerHash,mixHash]`. The L2 server verifies each submitted KawPow mix with a pinned native light-cache implementation; GPU hashing is done by the external miner. The verifier currently supports Linux/macOS. PoS/PoW rewards default to 50/50; the sealer gets a fixed bonus and a GPU-work NFT. Physical GPU-miner compatibility has not yet been verified.
* Default collection-mint royalty is selected by the collection creator; e.g. `royaltyBps: 1000` is 10%. Sales must use atomic `swap` for royalty enforcement. Plain `transfer` is a gift and does not charge a royalty.

Signed instruction examples (atomic values are decimal strings):

```js
import { buildTx, ix } from './tx.js';
import { PROGRAMS, NATIVE } from './runtime.js';

// Create a collection. The creator signs.
ix(PROGRAMS.NFT, 'createCollection', {
  creator, name: 'Worldtycoon Assets', symbol: 'WTA',
  royaltyBps: 1000, maxSupply: 10000, nonce: 1,
});

// Mint serial 0. The collection mintAuthority signs.
ix(PROGRAMS.NFT, 'mint', {
  collectionId, serial: 0, owner, metadataUri: 'ipfs://...', creatorNonce: 0,
  attributes: { kind: 'plot', plotId: '4:9', world: 'l2' },
});

// Secondary sale: BOTH seller and buyer must sign; 10% goes atomically to the collection creator.
ix(PROGRAMS.NFT, 'swap', { mintId, seller, buyer, price: '1000000000000' });

// Transparent native balance transfer. Sender signs.
ix(PROGRAMS.SYSTEM, 'transfer', { from: sender, to: recipient, amount: '1000000000000' });
```

In this module the program exports are `PROGRAMS.NFT`, `PROGRAMS.SYSTEM`, `PROGRAMS.TOKEN`, `PROGRAMS.STAKE`, and `PROGRAMS.BRIDGE`; build and submit signed transactions through the application's wallet/client. Bridge `bridge_withdraw` payload is `{from, amount, l1Address, nonce}` and is user-signed. Do not sign user actions using the game authority in a production-facing deployment.

## 5. Copy-paste integration checklist for the Worldtycoon agent

### Exact integration files

* **Backend runtime:** copy the complete `server/l2-solana/` directory,
  including its `ui/`, `package.json`, and all source modules, to
  `Worldtycoon/server/l2-solana/`.
* **Frontend panel:** import
  `server/l2-solana/ui/l2-experiment.js` from the frontend source tree. The
  sibling `ui/index.html` is only a standalone preview and is not required.
* **Testnet-only scripts:** `scripts/start-l2-testnet.sh`,
  `scripts/check-l2-testnet.mjs`, and `scripts/stop-l2-testnet.sh` are run from
  the Numista checkout. They are not frontend files or public game routes;
  adapt their paths/configuration if the game team needs a separate harness.

Exact source file list and destinations:

```text
server/l2-solana/                    -> Worldtycoon/server/l2-solana/ (entire directory)
server/l2-solana/ui/l2-experiment.js -> Worldtycoon/src/l2-experiment.js
scripts/start-l2-testnet.sh          -> scripts/start-l2-testnet.sh
scripts/check-l2-testnet.mjs         -> scripts/check-l2-testnet.mjs
scripts/stop-l2-testnet.sh           -> scripts/stop-l2-testnet.sh
```

The UI file is nested under `server/l2-solana/`; there is no top-level
`ui/l2-experiment.js`. Keep the three testnet scripts in the Numista checkout,
not in the public frontend.

1. Copy `server/l2-solana/` into `Worldtycoon/server/l2-solana/`. Keep its SQLite DB, key file and logs outside the source checkout (set `NUMISTACOIN_TESTNET_DIR`, `L2_DB_PATH`, `L2_GAME_DB_PATH`, `L2_KEYS_FILE`).
2. Ensure Node.js 22.13+ in the server runtime. No `npm install` is required. Start the L2 service as a separate process with `node server/l2-solana/server.js`; use a process manager for lifecycle/log rotation. The L1+L2 scripts in this repository assume the Numista repo's directory layout and should be adapted to Worldtycoon rather than copied blindly.
3. Configure the game's API client to send `X-Game-Layer: l2` only while the selected mode is `l2`. Example helper:

   ```js
   export const gameMode = {
     current: localStorage.getItem('gameLayer') ?? 'l1',
     select(layer) {
       this.current = layer;
       localStorage.setItem('gameLayer', layer);
       window.dispatchEvent(new CustomEvent('game-layer-changed', { detail: layer }));
     },
     headers() { return this.current === 'l2' ? { 'X-Game-Layer': 'l2' } : {}; },
   };
   ```

4. In the top navigation, render the `L1 Privacy Mode` / `L2 Fast Solana Mode` control behind `import.meta.env.VITE_ENABLE_L2_EXPERIMENT === 'true'`; call `gameMode.select('l1'|'l2')`. Keep the L1 state store and API behavior unchanged when mode is `l1`.
5. Add the L2 panel mount from the previous section in a separate route/tab/drawer. Use `VITE_ENABLE_L2_EXPERIMENT=true` only in the experimental frontend build. Dispose its refresh timer when unmounted.
6. Route the existing game's actions to `/api/<action>` with the layer header, or call `/api/l2/game/<action>` explicitly. Ensure the authenticated player identity is server-verified. Produce the action's validated resulting docs and pass them in `patch`; the current backend does not execute Worldtycoon game rules.
7. Test a read (`GET /api/l2/game/players`), a register/action, and a document read; then test switching back to L1 and verify no L2 header is sent. Finally test with `node server/l2-solana/test-solana-l2.mjs` and `node scripts/check-l2-testnet.mjs`.

### Exact bridge, staking, Stratum, NFT, and game payloads

Amounts are decimal strings in atomic units (`10^12` atomic units per NUM).
Transaction instruction objects below must be placed in a signed transaction
and submitted to `POST /api/l2/tx`; unsigned instructions are not accepted.

Request a deposit address:

```http
GET /api/l2/bridge/deposit-address?address=numL2_<recipient-public-key>
```

Response:

```json
{"paymentId":"<8-byte-hex-payment-id>","l1Address":"<integrated-L1-address>"}
```

After the user sends a shielded L1 payment to `l1Address`, the bridge credits
the recipient 1:1 after the confirmation threshold.

An L2-to-L1 exit is a user-signed instruction:

```json
{
  "program":"Bridge",
  "type":"bridge_withdraw",
  "args":{
    "from":"numL2_<sender>",
    "amount":"1000000000000",
    "l1Address":"<fresh-L1-stealth-address>",
    "nonce":1
  }
}
```

The full signed transaction is posted as
`{"tx":{"feePayer":"numL2_<sender>","recentBlockhash":"<recent-blockhash>","instructions":[<instruction>],"signatures":{"numL2_<sender>":"<base64-ed25519-signature>"}}}`
to `/api/l2/tx?wait=1`. The response is
`{"signature":"<transaction-signature>","result":<receipt-or-null>}`.
An included receipt has exactly `hash`, `err`, `fee`, `events`, `slot`,
`blockHash`, and `tx` fields; a successful execution has `err: null`.
The exit is rejected if its amount exceeds `deposited - withdrawn`; accepted
exits are paid only after their L2 epoch is anchored on L1. `GET
/api/l2/bridge/status` returns
`{"deposited":"<atomic>","withdrawn":"<atomic>","backing":"<atomic>","pendingExits":0,"authority":"numL2_<key>","lastAnchoredEpoch":-1}`.

Staking uses the following `Stake` instructions; each instruction is submitted
in the same signed-transaction envelope:

```json
{"program":"Stake","type":"stake_deposit","args":{"validator":"numL2_<validator>","amount":"1000000000000","commissionBps":1000}}
{"program":"Stake","type":"stake_delegate","args":{"delegator":"numL2_<delegator>","validator":"numL2_<validator>","amount":"1000000000000"}}
{"program":"Stake","type":"stake_unstake","args":{"delegator":"numL2_<delegator>","validator":"numL2_<validator>","amount":"1000000000000"}}
{"program":"Stake","type":"stake_withdraw","args":{"delegator":"numL2_<delegator>","validator":"numL2_<validator>"}}
```

The validator signs `stake_deposit`; the delegator signs the other
instructions. `stake_withdraw` only succeeds after the configured two-epoch
cooldown. The same receipt fields apply; events are
`{"type":"stake_deposit","validator":"<validator>","amount":"<atomic>"}`,
`{"type":"stake_delegate","validator":"<validator>","delegator":"<delegator>","amount":"<atomic>"}`,
`{"type":"stake_unstake","validator":"<validator>","availableEpoch":<number>}`,
and `{"type":"stake_withdraw","amount":"<atomic>"}`.

Connect a GPU-prover client to `stratum+tcp://<reachable-host>:3335` (the
server binds `0.0.0.0`; that wildcard is not a remote client address). Each
message is JSON followed by a newline:

```json
{"id":1,"method":"mining.subscribe","params":["agent/1.0"]}
{"id":2,"method":"mining.authorize","params":["numL2_<prover>.worker","x"]}
{"id":3,"method":"mining.submit","params":["numL2_<prover>.worker","<job-id>","<nonce-hex>","<header-hash>","<mix-hash>"]}
```

Subscribe response:
`{"id":1,"result":[[["mining.notify","numl2"]],"<extranonce1>",8],"error":null}`.
Authorization and accepted shares reply with
`{"id":2,"result":true,"error":null}` and
`{"id":3,"result":true,"error":null}`. Active work is sent as
`{"id":null,"method":"mining.set_target","params":["<64-hex-share-target>"]}`
and `{"id":null,"method":"mining.notify","params":["<job-id>","<header-hash>","<seed-hash>","<64-hex-share-target>",true,<height>,"<bits>"]}`.
Submit a KawPow share with
`{"id":3,"method":"mining.submit","params":["numL2_<prover>.worker","<job-id>","<nonce-hex>","<header-hash>","<mix-hash>"]}`.
The verifier recomputes the mix hash and share result at the advertised height.
Rejected or stale shares have `result:false` and an error tuple. GPU hashing
is external; the L2 server validates the GPU miner's submitted proof.

NFT instruction examples (a `royaltyBps` value of `1000` configures a 10%
creator royalty for that collection):

```json
{"program":"MetaplexNft","type":"createCollection","args":{"creator":"numL2_<creator>","name":"Example","symbol":"EX","royaltyBps":1000,"maxSupply":0,"nonce":42}}
{"program":"MetaplexNft","type":"mint","args":{"collectionId":"<collection-id>","serial":0,"owner":"numL2_<owner>","metadataUri":"https://example.invalid/nft/0","attributes":{"itemId":"example-0"}}}
{"program":"MetaplexNft","type":"swap","args":{"mintId":"<mint-id>","seller":"numL2_<seller>","buyer":"numL2_<buyer>","price":"2500000000000"}}
```

Creator signs collection creation; the collection mint authority signs mint;
both seller and buyer sign swap. Swap atomically transfers the NFT and price,
crediting the configured royalty. Royalties are collection-configurable; the
built-in Worldtycoon collection defaults to 5%, not 10%. Included transaction
receipts contain the fields described above; creation and mint events include
the generated `collectionId` and `mintId`, while a swap emits
`{"type":"nft_transfer","mintId":"<mint-id>","to":"<buyer>","price":"<atomic>","royalty":"<atomic>"}`.

Fast L2 game actions use the existing `/api/<game-action>` route with
`X-Game-Layer: l2`, or can be posted directly to `/api/l2/game/<game-action>`:

```http
POST /api/plots/buy
X-Game-Layer: l2
Content-Type: application/json
```

```json
{"player":"numL2_<player>","payload":{"x":3,"y":4},"patch":[{"ns":"plots","id":"3:4","doc":{"x":3,"y":4,"level":1}}]}
```

The L2 route is `/api/l2/game/plots/buy`; the waited game-relay response is
`{"signature":"<transaction-signature>","status":"finalized","err":null,"slot":123,"events":[{"game":true,"type":"game_action","player":"numL2_<player>","action":"plots/buy","seq":1}]}`.
On the WebSocket `/ws`, `slotSubscribe` is acknowledged with
`{"jsonrpc":"2.0","id":1,"result":1}` and subsequent events have the shape
`{"method":"slotNotification","params":{"slot":123,"epoch":3,"hash":"<block-hash>","txCount":1}}`.

## 6. Important prototype limits

L1 anchor/exit RPCs need the experimental C++ patch and wallet RPC; no real-daemon bridge run is claimed here. The hardfork patch has no dedicated `BRIDGE_DEPOSIT` tag; deposits currently use integrated payment IDs. L1 RingCT amounts prevent consensus-enforced royalties. KawPow verification uses a pinned native light-cache dependency, but physical GPU miners and production mining operations have not been verified. The first L1 anchor authority is trust-on-first-use; NFT bridge key linking is a prototype. Review [`docs/PROTOCOL_SPEC_V2.md`](docs/PROTOCOL_SPEC_V2.md) before treating this as production-ready.
