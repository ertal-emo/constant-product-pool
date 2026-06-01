#!/usr/bin/env bash
set -euo pipefail

SRC="src/ConstantProductPool.sol"
OUT="build"
OPTIMIZE=0
RUNS=200
ABI_ONLY=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --src) SRC="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --optimize) OPTIMIZE=1; shift ;;
    --runs) RUNS="$2"; shift 2 ;;
    --abi-only) ABI_ONLY=1; shift ;;
    -h|--help) printf 'usage: compile.sh [--src file] [--out dir] [--optimize] [--runs n] [--abi-only]\n'; exit 0 ;;
    *) printf 'unknown flag: %s\n' "$1" >&2; exit 2 ;;
  esac
done

SOLC="${SOLC_BIN:-solc}"
command -v "$SOLC" >/dev/null 2>&1 || { printf 'compiler not found: %s\n' "$SOLC" >&2; exit 3; }

mkdir -p "$OUT"

ARGS=(--bin --abi -o "$OUT" --overwrite)
if [ "$ABI_ONLY" -eq 1 ]; then
  ARGS=(--abi -o "$OUT" --overwrite)
elif [ "$OPTIMIZE" -eq 1 ]; then
  ARGS+=(--optimize --optimize-runs "$RUNS")
fi

"$SOLC" "${ARGS[@]}" "$SRC" || exit 4
printf 'artifacts: %s\n' "$OUT"
