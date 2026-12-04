#!/usr/bin/env bash
set -Eeuo pipefail

DATA_DIR="${NUMISTACOIN_TESTNET_DIR:-$HOME/.numstacoin-testnet}"
RUN_DIR="$DATA_DIR/run"
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

stop_pidfile() {
  local name="$1" file="$RUN_DIR/$1.pid" pid
  [[ -f "$file" ]] || return 0
  pid="$(cat "$file")"
  if [[ ! "$pid" =~ ^[0-9]+$ ]]; then
    echo "Invalid PID file $file; refusing to signal anything." >&2
    return 1
  fi
  if ! kill -0 "$pid" 2>/dev/null; then
    rm -f "$file"
    echo "$name is already stopped (stale PID removed)."
    return 0
  fi
  local cmd
  cmd="$(tr '\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null || true)"
  case "$name" in
    numistad) [[ "$cmd" == *"numistad"* && "$cmd" == *"$DATA_DIR/l1"* ]] ;;
    wallet-rpc) [[ "$cmd" == *"wallet-rpc"* && "$cmd" == *"58083"* ]] ;;
    l2-node) [[ "$cmd" == *"$ROOT/server/l2-solana/server.js"* ]] &&
      tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | grep -Fxq "NUMISTACOIN_TESTNET_DIR=$DATA_DIR" ;;
    *) false ;;
  esac || {
    echo "PID $pid does not match expected $name command; refusing to kill it." >&2
    return 1
  }
  kill -TERM "$pid"
  for _ in $(seq 1 50); do
    if ! kill -0 "$pid" 2>/dev/null; then rm -f "$file"; echo "Stopped $name."; return 0; fi
    sleep 0.1
  done
  echo "$name (pid $pid) did not stop on SIGTERM; leaving it running." >&2
  return 1
}

# Stop clients before their L1 dependency. No broad pkill/killall is used.
stop_pidfile l2-node
stop_pidfile wallet-rpc
stop_pidfile numistad
