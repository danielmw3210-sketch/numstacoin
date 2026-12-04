# Numista Protocol v2 (experimental): NFT layer, L2 anchoring, privacy bridge

Branch `exp/solana-l2-privacy-bridge`. Experimental only. It is NOT active on production (`numista_testnet`, ports 48080-48083).

## 1. L1 hardfork `HF_V2_NFT_LAYER` (= 18)
Set in `src/cryptonote_config.h`. It activates only on the **testnet / stagenet fork tables** in `src/hardforks/hardforks.cpp`
(`HF_V2_NFT_LAYER_TESTNET_HEIGHT` / `_STAGENET_HEIGHT`, overridable at build time with `-D`). Version 17 is the prior fork in those tables.
The production `numista_testnet` table has no v18, so the live daemon and `main` are unaffected.
`MAX_HF_VERSION` is 18. Experiment ports: P2P `58080`, RPC `58081` (`nft_fork_experiment` namespace).

## 2. `tx_extra` tags (`src/cryptonote_basic/tx_extra.h`)
| Tag | Byte | Consensus rule |
|---|---|---|
| NFT_COLLECTION | 0x06 | id = SHA256("NumistaNFTCollectionV1" ‖ creator ‖ nonce); unique; carries creator, mint_authority, royalty_bps, max_supply, mutable flag |
| NFT_MINT | 0x07 | mint_id = SHA256(collection_id ‖ serial ‖ creator_nonce); serial must equal the collection's minted counter; signed by mint_authority; max_supply enforced; duplicate ids rejected |
| NFT_TRANSFER | 0x08 | signed by current owner; `sequence` must equal the NFT's sequence (prevents double spend / replay); royalty accrued in the ledger |
| NFT_BURN | 0x09 | owner-signed; the id stays as a tombstone, so it can never be re-minted |
| L2_STATE_ROOT | 0x0A | L2 epoch, slot, Merkle state root, prev_root, authority signature. First anchor registers the authority (trust on first use); later anchors need prev_root == tip root, epoch == tip+1, strictly increasing slot, same authority |
| BRIDGE_EXIT | 0x0B | unique exit_id; l2_epoch must be <= the anchored tip epoch; signed by the anchor authority |

Rules are applied and reverted per block by `nft_ledger.{h,cpp}` (hooked in `Blockchain::add_new_block`, pop and init; txs checked in `check_nft_tx` and the pool).
Malformed v2 tags are rejected after activation. Before activation the tags are ignored at block level, and the pool rejects them (relay policy).

### Known limits (honest)
* L1 uses RingCT, so amounts are hidden. **Royalty payment cannot be consensus-enforced on L1.** The ledger only records the accrued royalty. Atomic, enforced royalties are on L2 (`MetaplexNftProgram.swap`).
* The RingCT payout that accompanies BRIDGE_EXIT is not verifiable by consensus. The exit tag provides replay protection and anchor linkage.
* **`TX_EXTRA_TAG_BRIDGE_DEPOSIT` was NOT added.** Deposits use payment-id integrated addresses (no consensus change). A dedicated tag would need a further C++ change.
* L1 signatures use the wallet spend key, so L1 anchors and exits are signed by the wallet RPC, not by the Node ed25519 keys.
* The L1 C++ was only checked with `-fsyntax-only`. No full build, link or daemon run was done.

### RPC
Daemon: `get_nft_mint`, `get_nfts_by_owner`, `get_collection_stats`, `get_l2_anchor`, `get_bridge_exit`.
Wallet: `create_collection`, `mint_nft`, `transfer_nft`, `burn_nft`, `l2_anchor_state_root`, `l2_bridge_exit`.

## 3. Build guide (does not touch the live binary)
```
git checkout exp/solana-l2-privacy-bridge
# or, on another tree: git apply docs/hardfork-v2-l1-protocol.patch   (docs/hardfork-v2-l1-anchor.patch is an identical copy)
mkdir build-exp && cd build-exp && cmake .. && make -j$(nproc) daemon simplewallet wallet_rpc_server
./bin/numistad --testnet --p2p-bind-port 58080 --rpc-bind-port 58081 --data-dir ~/.numista-exp --non-interactive
```
Use a separate `--data-dir` and never run it on 48080-48083. Binary names follow your tree. The patch is against the tree as it was before this work.

## 4. L2 (`server/l2-solana/`)
Dependency-free Node (>= 22.13, `node:sqlite`). Run `node server/l2-solana/server.js`. Test: `node server/l2-solana/test-solana-l2.mjs`.
Ports: RPC/WS/REST `58899`, Stratum `3335`. Ports 48080-48083 are refused by config.

* **Runtime** (`runtime.js`): ed25519 `numL2_` accounts, PDAs, slot clock (default 1000 ms), tx receipts, SQLite KV and a Merkle root over (accounts, game world). Programs: System, Token (L2-NUM, sNUM, gNUM, custom), MetaplexNft (collections, mint, atomic `swap` with creator royalty, burn), Worldtycoon, Stake, Bridge.
* **Admin**: the genesis treasury earns **10 L2-NUM per block** (`adminBlockReward`). This is unbacked emission. It is counted as `emitted` and cannot be bridged out beyond real L1 vault backing.
* **Consensus** (`consensus.js`): stake-weighted PoS slot leaders (`stake_deposit/delegate/unstake/withdraw`, cooldown), 2/3-stake attestation finality, GPU PoW checkpoint shares over Stratum, 50/50 PoS/PoW reward split (configurable), Proof-of-GPU-Work NFT drop with rarity roll, one L1 anchor per epoch.
* **Bridge** (`bridge.js`): deposits via integrated address, confirmation-gated 1:1 mint. Exits burn L2-NUM, capped by vault backing, and are paid on L1 only after their epoch is anchored. L1 NFTs are lock/mint-receipt/burn/release.
* **Game mode** (`game.js`, `rpc.js`): the game already exists, so only backend endpoints were built. `/api/l2/game/<action>` and `X-Game-Layer: l2` route any game action into a state-committed action/document store in the isolated `l2GameState.sqlite`. The game's own rules supply the `patch` documents. Owner namespace protection is enforced.
* **UI** (`ui/l2-experiment.js`): `mountL2Experiment(root, env)` returns null unless `VITE_ENABLE_L2_EXPERIMENT === 'true'`. It has a layer switcher, explorer, staking, provers, NFT and bridge views. It sets `window.gameLayerHeaders()` for the game's fetch calls.

### Limitations
* This repo has no `server/` or Vite app besides this package, and `/home/ubuntu/...` paths do not exist, so `npm run build` and `src/` UI integration do not apply. The UI ships standalone.
* The PoW is a placeholder SHA-256d, not KawPow. Real GPU miners will not work against it.
* Tests use an in-process `MockL1` that mirrors the C++ rules. `RpcL1Client` (`L1_MODE=rpc`) is untested against a real daemon.
* The anchor authority is trust-on-first-use. The NFT bridge's L1 key linking is an unauthenticated prototype.
* Layout is flat (runtime.js includes state, Merkle and programs), not split into `state.js`, `merkle.js` and `programs/`. Routes are in `rpc.js`, not `server/routes/l2.js`.
