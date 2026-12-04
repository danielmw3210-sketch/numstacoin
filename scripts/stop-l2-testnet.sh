#!/usr/bin/env bash
set -u

DATA_DIR="${NUMISTA_TESTNET_DATA_DIR:-$HOME/.numstacoin-testnet}"
RUN_DIR="$DATA_DIR/run"
stopped=0
failed=0

stop_process() {
  local name="$1"
  local pid_file="$RUN_DIR/$name.pid"
  local identity_file="$RUN_DIR/$name.identity"
  [[ -f "$pid_file" ]] || return 0

  local pid identity cmd
  IFS= read -r pid <"$pid_file" || pid=''
  IFS= read -r identity <"$identity_file" 2>/dev/null || identity=''
  if [[ ! "$pid" =~ ^[0-9]+$ || -z "$identity" ]]; then
    echo "Invalid PID/identity for $name; leaving files untouched." >&2
    failed=1
    return 0
  fi
  if [[ ! -r "/proc/$pid/cmdline" ]]; then
    rm -f -- "$pid_file" "$identity_file"
    echo "$name is already stopped."
    return 0
  fi
  cmd="$(tr '\0' ' ' <"/proc/$pid/cmdline")"
  if [[ "$cmd" != *"$identity"* ]]; then
    echo "PID $pid no longer matches $name; refusing to signal it." >&2
    failed=1
    return 0
  fi

  kill -TERM "$pid" 2>/dev/null || true
  for _ in {1..10}; do
    [[ -r "/proc/$pid/cmdline" ]] || break
    sleep 1
  done
  if [[ -r "/proc/$pid/cmdline" ]]; then
    cmd="$(tr '\0' ' ' <"/proc/$pid/cmdline")"
    if [[ "$cmd" == *"$identity"* ]]; then kill -KILL "$pid" 2>/dev/null || true; fi
  fi
  rm -f -- "$pid_file" "$identity_file"
  echo "Stopped $name (pid $pid)."
  stopped=1
}

stop_process l2
stop_process wallet-rpc
stop_process monerod
if (( failed != 0 )); then exit 1; fi
if (( stopped == 0 )); then echo "No L1/L2 testnet processes were running."; fi
