#!/usr/bin/env bash
# Scan apps that are NOT marked broken: true; run pixlet render (default config) and list failures.
#
# Usage (from repo root):
#   ./.github/scripts/scan-unmarked-apps.sh
#   ./.github/scripts/scan-unmarked-apps.sh -j 8
#   ./.github/scripts/scan-unmarked-apps.sh -j 8 -t 45s
#   ./.github/scripts/scan-unmarked-apps.sh -o failures.txt
#
# Each app is rendered to a temp .webp (nothing written under apps/).
# Requirements: pixlet on PATH.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
JOBS=1
TIMEOUT="30s"
OUT=""

usage() {
  cat <<'EOF'
Scan unmarked apps with pixlet render (no config args — same as a bare store preview).

Options:
  -j N   Parallel workers (default 1)
  -t D   --timeout for each render (default 30s)
  -o F   Write failure logs to F (default scan-unmarked-failures-TIMESTAMP.txt in repo root)
  -h    Help
EOF
  exit "${1:-0}"
}

while getopts ":j:t:o:h" opt; do
  case "$opt" in
    j) JOBS="$OPTARG" ;;
    t) TIMEOUT="$OPTARG" ;;
    o) OUT="$OPTARG" ;;
    h) usage 0 ;;
    *) usage 1 ;;
  esac
done

cd "$REPO_ROOT"

if ! command -v pixlet >/dev/null 2>&1; then
  echo "error: pixlet not found on PATH" >&2
  exit 1
fi

if [[ -z "$OUT" ]]; then
  OUT="${REPO_ROOT}/scan-unmarked-failures-$(date +%Y%m%d-%H%M%S).txt"
fi

TMPDIR="${TMPDIR:-/tmp}"
COUNTER="${TMPDIR}/scan-unmarked-$$.count"
LOCKDIR="${TMPDIR}/scan-unmarked-$$.lockdir"
FAILURES="${TMPDIR}/scan-unmarked-$$.failures"
echo 0 > "$COUNTER"
: > "$FAILURES"

TARGETS_FILE="${TMPDIR}/scan-unmarked-$$.targets"
: > "$TARGETS_FILE"
while IFS= read -r d; do
  m="${d}/manifest.yaml"
  [[ -f "$m" ]] || continue
  grep -qE '^broken:[[:space:]]*true' "$m" && continue
  echo "$d" >> "$TARGETS_FILE"
done < <(find apps -mindepth 1 -maxdepth 1 -type d | sort)

TOTAL=$(wc -l < "$TARGETS_FILE" | tr -d ' ')
echo "Repo: $REPO_ROOT"
echo "Unmarked apps: $TOTAL | workers: $JOBS | render --timeout: $TIMEOUT"
echo "Command: pixlet render --timeout $TIMEOUT -o <tmp> <app-dir>"
echo "Failures log: $OUT"
echo ""

bump_progress() {
  while ! mkdir "$LOCKDIR" 2>/dev/null; do sleep 0.005; done
  local n
  n=$(cat "$COUNTER")
  n=$((n + 1))
  echo "$n" > "$COUNTER"
  rmdir "$LOCKDIR" 2>/dev/null || true
  echo "$n"
}

render_one() {
  local target="$1"
  local name="${target#apps/}"
  local n log status line outwebp
  log=$(mktemp "${TMPDIR}/pixlet-render.XXXXXX")
  outwebp="${log}.webp"

  if pixlet render --silent --timeout "$TIMEOUT" -o "$outwebp" "$target" >"$log" 2>&1; then
    status=OK
    line=""
  else
    status=FAIL
    line=$(tail -8 "$log" | tr '\n' ' ' | sed 's/|/ /g' | cut -c1-240)
    {
      echo "=== $name ==="
      echo "pixlet render --timeout $TIMEOUT -o <tmp> $target"
      cat "$log"
      echo ""
    } >> "$FAILURES"
  fi

  rm -f "$log" "$outwebp"
  n=$(bump_progress)
  printf '[%5s/%s] %-4s %s\n' "$n" "$TOTAL" "$status" "$name"
  if [[ "$status" == FAIL && -n "$line" ]]; then
    printf '              %s\n' "$line"
  fi
}

export -f render_one bump_progress
export TOTAL TIMEOUT COUNTER LOCKDIR FAILURES TMPDIR

if [[ "$JOBS" -le 1 ]]; then
  while IFS= read -r target; do
    [[ -n "$target" ]] || continue
    render_one "$target"
  done < "$TARGETS_FILE"
else
  while IFS= read -r target; do
    [[ -n "$target" ]] || continue
    echo "$target"
  done < "$TARGETS_FILE" | xargs -P "$JOBS" -I{} bash -c 'render_one "$@"' _ {}
fi

if [[ -f "$FAILURES" && -s "$FAILURES" ]]; then
  cp "$FAILURES" "$OUT"
  FAIL_COUNT=$(grep -c '^=== ' "$OUT" || true)
else
  : > "$OUT"
  FAIL_COUNT=0
fi

echo ""
echo "Done. Rendered $TOTAL apps, $FAIL_COUNT failure(s)."
echo "Full failure output: $OUT"

rm -f "$TARGETS_FILE" "$COUNTER" "$FAILURES"
rmdir "$LOCKDIR" 2>/dev/null || true