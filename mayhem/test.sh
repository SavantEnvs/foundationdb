#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Runs upstream's own TEST_CASEs (flow_test / fdbrpc_test, built by build.sh with normal flags) for the
# code the fuzz targets reach: the trusted-subnet parser, JWKS, address parsing, HTTP and base64 helpers.
# Each runner prints "<P> tests passed; <F> tests failed."; a filter that runs no passing test counts as
# a failure, so a neutered binary (no output) fails the oracle.
B="$SRC/mayhem/build/test/bin"
for r in flow_test fdbrpc_test; do
  [ -x "$B/$r" ] || { echo "missing $B/$r — run mayhem/build.sh first" >&2; emit_ctrf "fdb-unittest" 0 1; exit 1; }
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
passed=0 failed=0
run_suite() {
  local runner="$1" filter="$2" out p f
  out=$(cd "$work" && timeout 600 "$B/$runner" --seed 1 -f "$filter" 2>&1)
  local line
  line=$(printf '%s\n' "$out" | grep -E '^-?[0-9]+ tests passed; [0-9]+ tests failed\.$' | tail -1)
  if [ -z "$line" ]; then
    echo "FAIL $runner $filter: no result line"; printf '%s\n' "$out" | tail -5
    failed=$((failed + 1)); return
  fi
  p=$(printf '%s' "$line" | sed -E 's/^(-?[0-9]+) tests passed.*/\1/')
  f=$(printf '%s' "$line" | sed -E 's/.*; ([0-9]+) tests failed\./\1/')
  if [ "$p" -le 0 ] || [ "$f" -ne 0 ]; then
    echo "FAIL $runner $filter: $line"; failed=$((failed + (f > 0 ? f : 1)))
    [ "$p" -gt 0 ] && passed=$((passed + p))
  else
    echo "PASS $runner $filter: $line"; passed=$((passed + p))
  fi
}
run_suite flow_test /flow/Arena
run_suite flow_test /flow/network/
run_suite flow_test /flow/Hostname
run_suite fdbrpc_test /fdbrpc/allow_list
run_suite fdbrpc_test /fdbrpc/JsonWebKeySet
run_suite fdbrpc_test /fdbrpc/HTTP
run_suite fdbrpc_test /fdbrpc/Base64
emit_ctrf "fdb-unittest" "$passed" "$failed"
