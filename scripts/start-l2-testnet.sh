#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${NUMISTA_TESTNET_DATA_DIR:-$HOME/.numstacoin-testnet}"
RUN_DIR="$DATA_DIR/run"
LOG_DIR="$DATA_DIR/logs"
L1_DATA_DIR="$DATA_DIR/l1"
WALLET_DIR="$DATA_DIR/wallets"
L2_DATA_DIR="$DATA_DIR/l2"
L1_P2P_PORT=58080
L1_RPC_PORT=58081
WALLET_RPC_PORT=58083
L2_RPC_PORT=58899
STRATUM_PORT=3335

resolve_binary() {
  local override="$1"
  shift
  if [[ -n "$override" ]]; then
    [[ -x "$override" ]] || { printf 'Executable not found: %s\n' "$override" >&2; return 1; }
    printf '%s\n' "$override"
    return
  fi
  local candidate
  for candidate in "$@"; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
  done
  return 1
}

MONEROD="$(resolve_binary "${NUMISTAD_BIN:-}" \
  "$ROOT/build/bin/numistad" "$ROOT/build/bin/monerod" \
  "$ROOT/build-exp/bin/numistad" "$ROOT/build-exp/bin/monerod")" || {
    echo "Cannot find the testnet daemon. Build it or set NUMISTAD_BIN=/path/to/numistad." >&2
    exit 1
  }
WALLET_RPC="$(resolve_binary "${NUMISTA_WALLET_RPC_BIN:-}" \
  "$ROOT/build/bin/numista-wallet-rpc" "$ROOT/build/bin/monero-wallet-rpc" \
  "$ROOT/build/bin/wallet_rpc_server" "$ROOT/build-exp/bin/numista-wallet-rpc" \
  "$ROOT/build-exp/bin/monero-wallet-rpc" "$ROOT/build-exp/bin/wallet_rpc_server")" || {
    echo "Cannot find wallet RPC. Build it or set NUMISTA_WALLET_RPC_BIN=/path/to/wallet-rpc." >&2
    exit 1
  }

command -v node >/dev/null || { echo "node is required." >&2; exit 1; }
command -v curl >/dev/null || { echo "curl is required." >&2; exit 1; }
mkdir -p "$RUN_DIR" "$LOG_DIR" "$L1_DATA_DIR" "$WALLET_DIR" "$L2_DATA_DIR"
chmod 700 "$DATA_DIR" "$RUN_DIR" "$LOG_DIR" "$L1_DATA_DIR" "$WALLET_DIR" "$L2_DATA_DIR"

if [[ -e "$RUN_DIR/monerod.pid" || -e "$RUN_DIR/wallet-rpc.pid" || -e "$RUN_DIR/l2.pid" ]]; then
  echo "Found existing PID files under $RUN_DIR; run scripts/stop-l2-testnet.sh first." >&2
  exit 1
fi

port_is_open() {
  node -e '
    const net = require("node:net");
    const socket = net.connect({ host: "127.0.0.1", port: Number(process.argv[1]) });
    socket.setTimeout(800);
    socket.once("connect", () => { socket.destroy(); process.exit(0); });
    socket.once("error", () => process.exit(1));
    socket.once("timeout", () => { socket.destroy(); process.exit(1); });
  ' "$1"
}

for port in "$L1_P2P_PORT" "$L1_RPC_PORT" "$WALLET_RPC_PORT" "$L2_RPC_PORT" "$STRATUM_PORT"; do
  if port_is_open "$port"; then
    echo "Port $port is already in use; refusing to attach to or stop an existing service." >&2
    exit 1
  fi
done

cleanup_on_failure() {
  local status=$?
  if (( status != 0 )); then
    echo "Startup failed; stopping only processes started by this launcher." >&2
    "$ROOT/scripts/stop-l2-testnet.sh" || true
  fi
}
trap cleanup_on_failure EXIT

start_process() {
  local name="$1" identity="$2"
  shift 2
  "$@" >>"$LOG_DIR/$name.log" 2>&1 &
  local pid=$!
  printf '%s\n' "$pid" >"$RUN_DIR/$name.pid"
  printf '%s\n' "$identity" >"$RUN_DIR/$name.identity"
  sleep 0.3
  if ! kill -0 "$pid" 2>/dev/null; then
    echo "$name exited during startup; see $LOG_DIR/$name.log." >&2
    return 1
  fi
  echo "Started $name (pid $pid); log: $LOG_DIR/$name.log"
}

start_process monerod "$MONEROD" "$MONEROD" \
  --testnet --data-dir "$L1_DATA_DIR" \
  --p2p-bind-port "$L1_P2P_PORT" \
  --rpc-bind-ip 127.0.0.1 --rpc-bind-port "$L1_RPC_PORT" \
  --non-interactive --log-file "$LOG_DIR/monerod-daemon.log"

wait_rpc() {
  local url="$1" method="$2" response tries="${3:-60}"
  for ((i = 0; i < tries; i++)); do
    response="$(curl --silent --show-error --fail --max-time 2 \
      -H 'content-type: application/json' \
      --data "{\"jsonrpc\":\"2.0\",\"id\":\"launcher\",\"method\":\"$method\",\"params\":{}}" \
      "$url" 2>/dev/null)" || response=''
    if [[ "$response" == *'"result"'* && "$response" != *'"error"'* ]]; then return 0; fi
    sleep 1
  done
  echo "Timed out waiting for $method at $url; see logs under $LOG_DIR." >&2
  return 1
}

wait_rpc "http://127.0.0.1:$L1_RPC_PORT/json_rpc" get_block_count

WALLET_FILE="$WALLET_DIR/bridge-vault"
WALLET_PASSWORD_FILE="$DATA_DIR/wallet-password"
if [[ -e "$WALLET_FILE" || -e "$WALLET_FILE.keys" ]]; then
  if [[ ! -s "$WALLET_FILE" || ! -s "$WALLET_FILE.keys" || ! -s "$WALLET_PASSWORD_FILE" ]]; then
    echo "Incomplete bridge-vault wallet files in $WALLET_DIR; refusing to overwrite." >&2
    exit 1
  fi
  WALLET_PASSWORD="$(<"$WALLET_PASSWORD_FILE")"
else
  if [[ -e "$WALLET_PASSWORD_FILE" ]]; then
    echo "Password file exists without a complete bridge-vault wallet; refusing to overwrite." >&2
    exit 1
  fi
  WALLET_PASSWORD="$(node -e 'process.stdout.write(require("node:crypto").randomBytes(24).toString("hex"))')"
  printf '%s\n' "$WALLET_PASSWORD" >"$WALLET_PASSWORD_FILE"
  chmod 600 "$WALLET_PASSWORD_FILE"
fi

WALLET_ARGS=(
  --testnet
  --rpc-bind-ip 127.0.0.1 --rpc-bind-port "$WALLET_RPC_PORT"
  --daemon-address "127.0.0.1:$L1_RPC_PORT" --trusted-daemon
  --disable-rpc-login --non-interactive
  --log-file "$LOG_DIR/wallet-rpc-daemon.log"
)
if [[ -s "$WALLET_FILE" ]]; then
  WALLET_ARGS+=(--wallet-file "$WALLET_FILE" --password "$WALLET_PASSWORD")
else
  WALLET_ARGS+=(--wallet-dir "$WALLET_DIR")
fi
start_process wallet-rpc "$WALLET_RPC" "$WALLET_RPC" "${WALLET_ARGS[@]}"
wait_rpc "http://127.0.0.1:$WALLET_RPC_PORT/json_rpc" get_languages

if [[ ! -s "$WALLET_FILE" ]]; then
  WALLET_PASSWORD="$WALLET_PASSWORD" WALLET_RPC_PORT="$WALLET_RPC_PORT" node --input-type=module <<'NODE'
const response = await fetch(`http://127.0.0.1:${process.env.WALLET_RPC_PORT}/json_rpc`, {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({
    jsonrpc: '2.0',
    id: 'create-testnet-bridge-vault',
    method: 'create_wallet',
    params: { filename: 'bridge-vault', password: process.env.WALLET_PASSWORD, language: 'English' },
  }),
});
const body = await response.json();
if (!response.ok || body.error) throw new Error(`create_wallet failed: ${JSON.stringify(body.error ?? body)}`);
NODE
fi

export L1_MODE=rpc
export L1_RPC_URL="http://127.0.0.1:$L1_RPC_PORT/json_rpc"
export L1_WALLET_RPC_URL="http://127.0.0.1:$WALLET_RPC_PORT/json_rpc"
export L2_RPC_PORT L2_STRATUM_PORT
export L2_KEYS_FILE="$L2_DATA_DIR/keys.json"
export L2_DB_PATH="$L2_DATA_DIR/l2.sqlite"
export L2_GAME_DB_PATH="$L2_DATA_DIR/game.sqlite"
start_process l2 "$ROOT/server/l2-solana/server.js" node "$ROOT/server/l2-solana/server.js"

node "$ROOT/scripts/check-l2-testnet.mjs"
trap - EXIT
echo "L1 testnet and L2 launcher are ready. Stop them with scripts/stop-l2-testnet.sh."
