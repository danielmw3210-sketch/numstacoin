# Numista Coins command reference

This is a quick reference for common repository, build, test, and local
Numista testnet commands. Numista Coins is experimental: use testnet only,
and do not use it to store value or run production services.

## Get the source

Clone the repository with its submodules:

```sh
git clone --recursive https://github.com/danielmw3210-sketch/numstacoin.git
cd numstacoin
```

If you already have a clone, initialize or update its submodules:

```sh
git submodule update --init --recursive
```

## Build

The top-level Makefile provides these common targets:

| Command | What it does |
| --- | --- |
| `make` | Configure and build a release build, including test targets |
| `make cmake-release` | Configure a release build without compiling it |
| `make release` | Build release binaries without configuring tests |
| `make release-test` | Build a release configuration and run its tests |
| `make release-all` | Build a release configuration and test targets without running tests |
| `make debug` | Build debug binaries |
| `make cmake-debug` | Configure a debug build without compiling it |
| `make debug-test` | Build a debug configuration and run its tests |
| `make debug-asan` | Build debug binaries with address sanitizer |
| `make debug-test-asan` | Build and test a debug configuration with address sanitizer |
| `make debug-test-trezor` | Build and test with Trezor debug support |
| `make debug-all` | Build debug binaries and test targets without running tests |
| `make release-static` | Build a static release configuration |
| `make coverage` | Build and run debug tests with coverage enabled |
| `make fuzz` | Configure and build fuzz test targets; AFL compilers are required |
| `make depends target=<host-triplet>` | Build cross-compilation dependencies for a host triplet |

Use the available CPU cores for a build, for example:

```sh
make -j"$(nproc)" release-test
```

Alternatively, configure a dedicated CMake build directory and build/test it
directly:

```sh
cmake -S . -B build/numista \
  -D BUILD_TESTS=ON \
  -D BUILD_GUI_DEPS=ON \
  -D CMAKE_BUILD_TYPE=Release
cmake --build build/numista --parallel
ctest --test-dir build/numista --output-on-failure
```

The Makefile may put its output in an OS- and branch-specific directory under
`build/`. The exact location depends on the checkout type. The CMake example
above uses the explicit `build/numista` directory.

## Run tests

Run all tests in the explicit CMake build directory:

```sh
ctest --test-dir build/numista --output-on-failure
```

Run a selected test by name:

```sh
ctest --test-dir build/numista --output-on-failure -R '<test-name-pattern>'
```

For example, run only the unit test suite:

```sh
ctest --test-dir build/numista --output-on-failure -R unit_tests
```

For test suites, functional-test setup, or fuzzing details, see
[`tests/README.md`](tests/README.md).

## Start an offline Numista testnet node

This starts one isolated local node. `--offline` prevents DNS/checkpoint
lookups; it does not change the selected consensus network. The node uses a
dedicated data directory and keeps its RPC bound to loopback:

```sh
mkdir -p "$HOME/.numista-testnet-offline"
monerod --numista-testnet --offline \
  --data-dir "$HOME/.numista-testnet-offline" \
  --rpc-bind-ip 127.0.0.1
```

In another terminal, connect a wallet to that daemon:

```sh
monero-wallet-cli --numista-testnet \
  --daemon-address 127.0.0.1:48081
```

To keep the wallet itself from contacting any daemon, start it with
`--offline` instead. Offline wallets cannot refresh or submit transactions:

```sh
monero-wallet-cli --numista-testnet --offline
```

## Start a two-node local Numista P2P testnet

Run each node in a separate terminal. Both daemons use the same
`--numista-testnet` network, but must have separate data directories and
ports. `--add-exclusive-node` restricts each node to its listed peer; `--no-zmq`
avoids ZMQ port collisions for this basic local setup.

Terminal 1 (node A):

```sh
mkdir -p "$HOME/.numista-testnet-p2p/node-a"
monerod --numista-testnet --offline --no-zmq \
  --data-dir "$HOME/.numista-testnet-p2p/node-a" \
  --p2p-bind-ip 127.0.0.1 --p2p-bind-port 48080 \
  --rpc-bind-ip 127.0.0.1 --rpc-bind-port 48081 \
  --add-exclusive-node 127.0.0.1:48083
```

Terminal 2 (node B):

```sh
mkdir -p "$HOME/.numista-testnet-p2p/node-b"
monerod --numista-testnet --offline --no-zmq \
  --data-dir "$HOME/.numista-testnet-p2p/node-b" \
  --p2p-bind-ip 127.0.0.1 --p2p-bind-port 48083 \
  --rpc-bind-ip 127.0.0.1 --rpc-bind-port 48084 \
  --add-exclusive-node 127.0.0.1:48080
```

Check that both RPC endpoints respond:

```sh
curl --fail-with-body --silent --show-error http://127.0.0.1:48081/get_info
curl --fail-with-body --silent --show-error http://127.0.0.1:48084/get_info
```

The `get_info` responses include incoming and outgoing connection counts; use
them to confirm the peer link is established.

Connect a wallet to either node by using that node's RPC port:

```sh
monero-wallet-cli --numista-testnet \
  --daemon-address 127.0.0.1:48081
```

For nodes on different machines, bind P2P to a reachable interface, set the
peer to the other machine's address, and allow the P2P port through the host
firewall. For example, on one machine:

```sh
mkdir -p "$HOME/.numista-testnet-p2p/remote-node"
monerod --numista-testnet --offline --no-zmq \
  --data-dir "$HOME/.numista-testnet-p2p/remote-node" \
  --p2p-bind-ip 0.0.0.0 --p2p-bind-port 48080 \
  --rpc-bind-ip 127.0.0.1 \
  --add-exclusive-node 'PEER_PUBLIC_IP:48080'
```

Replace `PEER_PUBLIC_IP` with the reachable address of the other Numista
testnet node. Use `--add-peer` instead of `--add-exclusive-node` if this node
may connect to peers other than the one specified. Keep daemon RPC
loopback-only; do not expose unrestricted RPC.

The daemon and wallet default to Numista testnet, but the explicit
`--numista-testnet` flag is recommended. Do not combine network-selection
flags. Use `--mainnet` only to select the separate Monero mainnet.

## Query the local daemon

Check node status:

```sh
curl --fail-with-body --silent --show-error \
  http://127.0.0.1:48081/get_info
```

Call a daemon JSON-RPC method:

```sh
curl --fail-with-body --silent --show-error \
  -H 'Content-Type: application/json' \
  --data '{"jsonrpc":"2.0","id":"0","method":"get_info"}' \
  http://127.0.0.1:48081/json_rpc
```

Look up a Numista asset by its 32-byte (64-character hex) identifier:

```sh
curl --fail-with-body --silent --show-error \
  -H 'Content-Type: application/json' \
  --data '{"jsonrpc":"2.0","id":"0","method":"get_numista_asset","params":{"asset_id":"<64-hex-character-id>"}}' \
  http://127.0.0.1:48081/json_rpc
```

The complete daemon, wallet, and asset RPC method lists and request examples
are in the [game developer guide](gamedev.md).

## Wallet RPC

To run wallet RPC for a wallet file, choose a local RPC port and keep the
service bound to loopback:

```sh
monero-wallet-rpc --numista-testnet \
  --wallet-file '<wallet-file>' \
  --daemon-address http://127.0.0.1:48081 \
  --rpc-bind-ip 127.0.0.1 \
  --rpc-bind-port '<wallet-rpc-port>'
```

Wallet RPC authentication is enabled by default. Keep its credentials and
wallet secrets private. Do not expose wallet RPC or unrestricted daemon RPC
directly to the internet.

## Inspect command-line options

Use the binaries' built-in help and version options for the full set of
daemon, wallet CLI, and wallet RPC flags:

```sh
monerod --help
monerod --version
monero-wallet-cli --help
monero-wallet-rpc --help
```

If the binaries are not on `PATH`, run these options on the corresponding
binaries under your build directory.

## Clean build output

These Makefile targets remove generated build directories and prompt for
confirmation. Back up any wallet files stored under the affected directory
before proceeding:

```sh
make clean
make clean-all
```
