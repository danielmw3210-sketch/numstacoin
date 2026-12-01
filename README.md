# Numista Coins

Numista Coins is an experimental blockchain project intended to provide the
blockchain layer for a UK-based plot-purchase game. This repository is a
Monero-derived codebase being adapted for Numista; it is not the Monero network
and is not ready for production use.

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

The production profile is configured to continue the existing chain, but this
change has not been built or validated with a full test run. Back up the
existing database and verify both nodes agree on height and tip before
production use. Mainnet activation and game-backend deployment still require
operational validation.

For current Numista RPC connectivity and the implemented endpoint
list, see the [game developer guide](gamedev.md).

## Roadmap

1. Define the asset payload and issuer/owner authorization rules. The initial
   payload and signature rules are now in the codebase.
2. Integrate asset validation with transaction-pool and block consensus, and
   make asset state consistent across startup, block application, and chain
   reorganizations. The code path is implemented; Codespaces compilation and
   end-to-end consensus tests remain pending.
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
