# Numista Coins

Numista Coins is a Monero-derived blockchain project intended to provide the
blockchain layer for a UK-based plot-purchase game. It runs on its own network,
separate from Monero, and includes a Windows x64 release for Numista Mainnet.
Production deployment still requires operational verification.

## Project vision

The game is planned around purchasing plots and encountering game events, such
as discovering a building. Some buildings may allow the game to issue specific
in-game assets, including NFT-like stocks. The long-term goal is to represent
and settle supported game assets on the Numista Coins blockchain, alongside
game-backend services.

The first protocol prototype adds a versioned asset-operation payload to
transaction extra, with operations for issuer-authorized username registration,
asset creation and minting, plus owner-key-authorized transfers. It supports
collectible and fungible supply rules and signs a canonical, domain-separated
encoding. The public payload uses game usernames and dedicated asset keys,
not Monero wallet addresses.

Consensus validation activates version 17 on the Numista chain. The production
profile deliberately retains the existing chain identity and state: genesis,
network ID, address prefixes, ports, issuer/game-fund public keys, and the
existing 1,800-block history. This promotes all existing balances and assets
into production. The old `--numista-testnet` option is retained as a
compatibility alias; both selectors use the existing Numista data directory.
The Numista-specific asset daemon RPC and wallet commands are implemented.
Asset state is reconstructed from canonical blocks at startup and updated or
reverted as blocks are added, popped, and reorganized.

## External miner quickstart

The daemon and wallet CLI default to Numista mainnet; no network flag is
required. The daemon includes `79.72.95.24:48080` as its seed peer and will
sync the existing Numista chain automatically.

### Windows x64 release

Download the latest Windows x64 release from
[GitHub Releases](https://github.com/danielmw3210-sketch/numstacoin/releases/latest)
or use the [direct ZIP download](https://github.com/danielmw3210-sketch/numstacoin/releases/latest/download/numista-windows-x64.zip).
The release includes `monerod.exe`, `monero-wallet-cli.exe`, and
`monero-wallet-rpc.exe`. Verify the archive using the SHA-256 entry for
`numista-windows-x64.zip` in the
[release checksum file](https://github.com/danielmw3210-sketch/numstacoin/releases/latest/download/SHA256SUMS.txt).
These binaries use Numista Mainnet and support consensus hard fork v17; they
are not for Monero mainnet.

SHA-256 (`numista-windows-x64.zip`):
`3be13e46d536939be7e15abcfe4c675ccfe88307b5082f8cf8db1298d1c35da1`

Extract the archive, open PowerShell in the extracted folder, and start syncing
from the Numista seed peer:

```powershell
.\monerod.exe --seed-node 79.72.95.24:48080
```

Check progress with `status` in the daemon console. To create a wallet through
the public HTTPS daemon instead of a local node:

```powershell
.\monero-wallet-cli.exe `
  --generate-new-wallet .\miner-wallet `
  --daemon-address https://me.tail6f9a35.ts.net:443
```

Start the daemon and wait for it to finish syncing:

```sh
./monerod
```

In the daemon console, use `status` to check sync progress. Create a wallet
connected to your local node:

```sh
./monero-wallet-cli \
  --generate-new-wallet ./miner-wallet \
  --daemon-address http://127.0.0.1:48081
```

To open that wallet using the public HTTPS RPC instead:

```sh
./monero-wallet-cli \
  --wallet-file ./miner-wallet \
  --daemon-address https://me.tail6f9a35.ts.net:443
```

After the wallet is synced and you have its address, solo-mine from the
`monerod` console:

```text
start_mining <S-address> <threads>
```

Monero mainnet is separate and requires the explicit `--mainnet` flag.
Monero testnet, stagenet, and regtest remain selectable with `--testnet`,
`--stagenet`, and `--regtest`. Do not combine network flags. The historical
`numista-testnet` data directory is intentionally retained to preserve the
existing chain database.

The native emission curve remains unchanged until its normal Monero emission
calculation reaches the 0.3 NUM/minute tail. From that point, Numista's tail
floor is 2 NUM/minute (4 NUM per 120-second block); Monero retains its 0.3
NUM/minute floor.

## Project status

The Windows x64 release targets were built locally in Release mode with
`BUILD_TESTS=OFF`. They were cross-compiled successfully, but have not yet been
run on Windows; native runtime verification and a full test run remain pending.
Back up the existing database and verify both nodes agree on height and tip
before production use. Mainnet operation and game-backend deployment still
require end-to-end validation.

### Experimental L2 and Hardfork v2 status

The Solana-style L2 runtime, isolated testnet launcher, and Hardfork v2
testnet work are on the `exp/solana-l2-privacy-bridge` branch; they are not
included in this `main` branch or its releases. On that branch,
`node server/l2-solana/test-solana-l2.mjs` passed all 14 test groups locally.
Coverage includes one-second slots, 10 L2-NUM slot rewards, PoS staking,
KawPow Stratum share verification on port `3335`, NFT royalties, game patches,
state-root anchoring, and the L1↔L2 privacy bridge. This verifies the prototype
test suite, not production readiness or live L1 bridge operations.

The branch now verifies KawPow-compatible miner submissions against a native
light-cache implementation; GPU hashing is performed by an external miner.
The verifier package is GPL-3.0-or-later and currently supports Linux/macOS.
Physical GPU-miner interoperability and Windows verifier support remain
unverified. L2 accounts, balances, transactions, and state are transparent;
the bridge does not carry L1 stealth-address or RingCT privacy into L2.

The branch's `HF_V2_NFT_LAYER_TESTNET_HEIGHT=1` setting is for an isolated
testnet build only. A complete C++ build, daemon runtime, native Windows
verification, and release workflow have not been verified here. These
experimental branch capabilities are not present in this `main` branch.

For current Numista RPC connectivity and the implemented endpoint
list, see the [game developer guide](gamedev.md).

## Roadmap

1. Define the asset payload and issuer/owner authorization rules. The initial
   payload and signature rules are now in the codebase.
2. Integrate asset validation with transaction-pool and block consensus, and
   make asset state consistent across startup, block application, and chain
   reorganizations. The code path is implemented; full consensus and
   end-to-end tests remain pending.
3. Build and validate the production selector and reward boundary on the
   existing chain database; test restart and reorganization handling.
4. Configure the Worldtycoon backend to use `--numista-mainnet` and reconcile
   game-asset and native wallet balances against the daemon.
5. Complete operational monitoring, backup, and recovery checks before
   production launch.

## Build from source

The project uses CMake and the top-level Makefile. Dependencies and platform
specific build notes are documented in the
[Monero build guide](https://github.com/monero-project/monero#compiling-monero-from-source);
Numista-specific build requirements may change as the fork develops.

Clone this repository with its required submodules:

```sh
git clone --recursive https://github.com/danielmw3210-sketch/numstacoin.git
cd numstacoin
make
```

The build output is placed in `build/release/bin`. To build and run the test
suite:

```sh
make release-test
```

For the full build, test, and local testnet command reference, see
[`commands.md`](commands.md).

## Code and licensing

Numista Coins is based on the Monero codebase and includes code originally
copyrighted by the Monero Project and the CryptoNote developers. See
[LICENSE](LICENSE) and the copyright notices in individual files for the
applicable terms and attributions.
