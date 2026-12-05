#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="${NUMISTACOIN_TESTNET_DIR:-$HOME/.numstacoin-testnet}"
RUN_DIR="$DATA_DIR/run"
L1_DIR="$DATA_DIR/l1"
L1_RPC_PORT=58081
L1_P2P_PORT=58080
WALLET_RPC_PORT=58083
L2_RPC_PORT=58899
L2_STRATUM_PORT=3335

mkdir -p "$RUN_DIR" "$L1_DIR"
chmod 700 "$DATA_DIR" "$RUN_DIR" "$L1_DIR"

if [[ "$DATA_DIR" == "$HOME/.bitmonero" || "$DATA_DIR" == "$HOME/.numista" ]]; then
  echo "Refusing production/default data directory: $DATA_DIR" >&2
  exit 1
fi

if ! (cd "$ROOT/server/l2-solana" && node --input-type=commonjs -e "require('node-powhash')"); then
  echo "The KawPow verifier is not installed. Run: npm ci --prefix '$ROOT/server/l2-solana'" >&2
  exit 1
fi

for port in 48080 48081 48082 48083; do
  if node -e 'const s=require("net").connect(Number(process.argv[1]),"127.0.0.1"); s.once("connect",()=>process.exit(0)); s.once("error",()=>process.exit(1)); setTimeout(()=>process.exit(1),500)' "$port"; then
    echo "Refusing to start: live production port $port is already listening." >&2
    exit 1
  fi
done

for port in "$L1_P2P_PORT" "$L1_RPC_PORT" "$WALLET_RPC_PORT" "$L2_RPC_PORT" "$L2_STRATUM_PORT"; do
  if node -e 'const s=require("net").connect(Number(process.argv[1]),"127.0.0.1"); s.once("connect",()=>process.exit(0)); s.once("error",()=>process.exit(1)); setTimeout(()=>process.exit(1),500)' "$port"; then
    echo "Port $port is already in use; refusing to attach to an unknown service." >&2
    exit 1
  fi
done

find_binary() {
  local name="$1" override="$2" candidate
  if [[ -n "$override" ]]; then
    [[ -x "$override" ]] || { echo "Configured binary is not executable: $override" >&2; return 1; }
    printf '%s\n' "$override"
    return
  fi
  for candidate in "$ROOT/build/ubuntu-24.04-ninja-release/bin/$name" "$ROOT/build/Linux/release/bin/$name" "$ROOT/build/Release/bin/$name" "$ROOT/build/bin/$name"; do
    if [[ -x "$candidate" ]]; then printf '%s\n' "$candidate"; return; fi
  done
  echo "Could not find $name. Build the experimental daemon or set its binary environment variable." >&2
  return 1
}

start_process() {
  local name="$1" pidfile="$RUN_DIR/$1.pid" logfile="$RUN_DIR/$1.log"
  shift
  if [[ -f "$pidfile" ]]; then
    local old_pid
    old_pid="$(cat "$pidfile")"
    if [[ "$old_pid" =~ ^[0-9]+$ ]] && kill -0 "$old_pid" 2>/dev/null; then
      echo "$name already running (pid $old_pid); run scripts/stop-l2-testnet.sh first." >&2
      return 1
    fi
    rm -f "$pidfile"
  fi
  "$@" >>"$logfile" 2>&1 &
  local pid=$!
  printf '%s\n' "$pid" > "$pidfile"
  echo "Started $name (pid $pid); log: $logfile"
}

# Wallet RPC uses a dedicated testnet wallet only. It is optional because it needs a
# pre-created test wallet; no production wallet is generated, opened, or modified here.
if [[ -n "${NUMISTA_WALLET_RPC_BIN:-}" || -n "${NUMISTA_TESTNET_WALLET_FILE:-}" ]]; then
  MONEROD="$(find_binary monerod "${NUMISTAD_BIN:-${MONEROD_BIN:-}}")"
  start_process monerod "$MONEROD" \
    --testnet --non-interactive --no-igd \
    --data-dir "$L1_DIR" --log-file "$RUN_DIR/monerod.log" \
    --p2p-bind-ip 127.0.0.1 --p2p-bind-port "$L1_P2P_PORT" \
    --rpc-bind-ip 127.0.0.1 --rpc-bind-port "$L1_RPC_PORT"
  [[ -n "${NUMISTA_WALLET_RPC_BIN:-}" && -x "$NUMISTA_WALLET_RPC_BIN" ]] || {
    echo "Set NUMISTA_WALLET_RPC_BIN to an executable monero-wallet-rpc." >&2; exit 1;
  }
  [[ -f "${NUMISTA_TESTNET_WALLET_FILE:-}" ]] || {
    echo "Set NUMISTA_TESTNET_WALLET_FILE to an existing, dedicated testnet wallet." >&2; exit 1;
  }
  start_process wallet-rpc "$NUMISTA_WALLET_RPC_BIN" \
    --testnet --daemon-address "127.0.0.1:$L1_RPC_PORT" \
    --wallet-file "$NUMISTA_TESTNET_WALLET_FILE" --password '' \
    --rpc-bind-ip 127.0.0.1 --rpc-bind-port "$WALLET_RPC_PORT" \
    --disable-rpc-login --trusted-daemon --log-file "$RUN_DIR/wallet-rpc-daemon.log"
  export L1_MODE=rpc
else
  export L1_MODE=mock
  echo "Starting L2 with in-process MockL1; no daemon or wallet RPC endpoint is used."
fi

export NUMISTACOIN_TESTNET_DIR="$DATA_DIR"
export L2_KEYS_FILE="${L2_KEYS_FILE:-$DATA_DIR/l2-keys.json}"
export L2_DB_PATH="${L2_DB_PATH:-$DATA_DIR/l2-solana.sqlite}"
export L2_GAME_DB_PATH="${L2_GAME_DB_PATH:-$DATA_DIR/l2GameState.sqlite}"
export L2_RPC_PORT="$L2_RPC_PORT"
export L2_STRATUM_PORT="$L2_STRATUM_PORT"
export L1_RPC_URL="http://127.0.0.1:$L1_RPC_PORT/json_rpc"
export L1_WALLET_RPC_URL="http://127.0.0.1:$WALLET_RPC_PORT/json_rpc"

start_process l2-node env \
  NUMISTACOIN_TESTNET_DIR="$NUMISTACOIN_TESTNET_DIR" \
  L2_KEYS_FILE="$L2_KEYS_FILE" L2_DB_PATH="$L2_DB_PATH" L2_GAME_DB_PATH="$L2_GAME_DB_PATH" \
  L2_RPC_PORT="$L2_RPC_PORT" L2_STRATUM_PORT="$L2_STRATUM_PORT" \
  L1_MODE="$L1_MODE" L1_RPC_URL="$L1_RPC_URL" L1_WALLET_RPC_URL="$L1_WALLET_RPC_URL" \
  L1_VAULT_PUBKEY="${L1_VAULT_PUBKEY:-}" \
  node "$ROOT/server/l2-solana/server.js"

echo "Waiting for L1 and L2 RPC health checks..."
HEALTH_LOG="$RUN_DIR/startup-health.log"
for attempt in $(seq 1 40); do
  if node "$ROOT/scripts/check-l2-testnet.mjs" --quick >"$HEALTH_LOG" 2>&1; then
    echo "Experimental testnet ready."
    echo "  L1 P2P:       127.0.0.1:$L1_P2P_PORT"
    echo "  L1 RPC:       http://127.0.0.1:$L1_RPC_PORT/json_rpc"
    echo "  Wallet RPC:   http://127.0.0.1:$WALLET_RPC_PORT/json_rpc (optional)"
    echo "  L2 RPC/WS:    http://127.0.0.1:$L2_RPC_PORT  (WS /ws)"
    echo "  L2 Stratum:   stratum+tcp://0.0.0.0:$L2_STRATUM_PORT"
    echo "  Testnet data: $DATA_DIR"
    exit 0
  fi
  sleep 1
done
echo "Startup health check failed after 40 attempts. Last check output:" >&2
if [[ -f "$HEALTH_LOG" ]]; then cat "$HEALTH_LOG" >&2; fi
echo "Service logs are in $RUN_DIR; stop only these services with scripts/stop-l2-testnet.sh." >&2
exit 1
