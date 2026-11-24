#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
binary="$project_dir/target/release/bin/main"
temp_dir=$(mktemp -d /tmp/cjtop-smoke.XXXXXX)
burner_pid=""
churn_pid=""
cmdline_pid=""

cleanup() {
    if [[ -n "$burner_pid" ]]; then
        kill "$burner_pid" 2>/dev/null || true
        wait "$burner_pid" 2>/dev/null || true
    fi
    if [[ -n "$churn_pid" ]]; then
        kill "$churn_pid" 2>/dev/null || true
        wait "$churn_pid" 2>/dev/null || true
    fi
    if [[ -n "$cmdline_pid" ]]; then
        kill "$cmdline_pid" 2>/dev/null || true
        wait "$cmdline_pid" 2>/dev/null || true
    fi
    rm -rf "$temp_dir"
}
trap cleanup EXIT

pass=0
assert_success() {
    "$@"
    pass=$((pass + 1))
}

cd "$project_dir"
cjpm build >"$temp_dir/build.out" 2>"$temp_dir/build.err"
test ! -s "$temp_dir/build.err"
pass=$((pass + 1))

"$binary" --help >"$temp_dir/help.out" 2>"$temp_dir/help.err"
grep -q '^Usage: cjtop \[OPTIONS\]$' "$temp_dir/help.out"
test ! -s "$temp_dir/help.err"
pass=$((pass + 1))

"$binary" --version >"$temp_dir/version.out" 2>"$temp_dir/version.err"
grep -qx 'cjtop 0.2.0' "$temp_dir/version.out"
test ! -s "$temp_dir/version.err"
pass=$((pass + 1))

set +e
"$binary" --unknown >"$temp_dir/bad.out" 2>"$temp_dir/bad.err"
bad_code=$?
set -e
test "$bad_code" -eq 2
test ! -s "$temp_dir/bad.out"
grep -q 'argument error' "$temp_dir/bad.err"
pass=$((pass + 1))

for args in \
    '--interval-ms 99' \
    '--iterations 101' \
    '--limit 0' \
    '--sort unknown' \
    '--limit 1 --limit 2' \
    'operand'; do
    set +e
    # Word splitting is intentional here: every fixture contains only ASCII test tokens.
    "$binary" $args >"$temp_dir/invalid.out" 2>"$temp_dir/invalid.err"
    code=$?
    set -e
    test "$code" -eq 2
    test ! -s "$temp_dir/invalid.out"
    test -s "$temp_dir/invalid.err"
    pass=$((pass + 1))
done

"$binary" --iterations 1 --interval-ms 100 --limit 3 --sort pid --batch >"$temp_dir/pid.out" 2>"$temp_dir/pid.err"
grep -qx 'PID S CPU% MEM% RSS_KiB COMMAND' "$temp_dir/pid.out"
test "$(awk '$1 ~ /^[0-9]+$/ { count++ } END { print count + 0 }' "$temp_dir/pid.out")" -le 3
awk '$1 ~ /^[0-9]+$/ { if (seen && $1 < previous) exit 1; previous=$1; seen=1 } END { if (!seen) exit 1 }' "$temp_dir/pid.out"
grep -q '^%Cpu(s): .* us, .* sy, .* id$' "$temp_dir/pid.out"
grep -q '^MiB Mem :' "$temp_dir/pid.out"
grep -q '^Tasks: .* running, .* sleeping, .* stopped, .* zombie,' "$temp_dir/pid.out"
pass=$((pass + 1))

"$binary" --iterations 2 --interval-ms 100 --limit 2 --sort memory --batch >"$temp_dir/multi.out" 2>"$temp_dir/multi.err"
grep -qx 'Sample 1/2' "$temp_dir/multi.out"
grep -qx 'Sample 2/2' "$temp_dir/multi.out"
test "$(grep -c '^PID S CPU% MEM% RSS_KiB COMMAND$' "$temp_dir/multi.out")" -eq 2
pass=$((pass + 1))

"$binary" --iterations 1 --interval-ms 100 --limit 1 >"$temp_dir/ansi.out" 2>"$temp_dir/ansi.err"
LC_ALL=C grep -qF $'\033[H\033[2Jcjtop - refresh 1' "$temp_dir/ansi.out"
pass=$((pass + 1))

"$binary" --iterations 1 --interval-ms 100 --limit 1 --no-clear >"$temp_dir/no-clear.out" 2>"$temp_dir/no-clear.err"
if LC_ALL=C grep -q $'\033' "$temp_dir/no-clear.out"; then
    echo 'unexpected ANSI escape in --no-clear output' >&2
    exit 1
fi
pass=$((pass + 1))

set +e
timeout 0.6s "$binary" --interval-ms 100 --limit 1 >"$temp_dir/live.out" 2>"$temp_dir/live.err"
live_code=$?
set -e
test "$live_code" -eq 124
test "$(LC_ALL=C grep -aoF $'\033[H\033[2J' "$temp_dir/live.out" | wc -l)" -ge 2
pass=$((pass + 1))

sh -c 'while :; do sleep 1; done' cjtop-cmdline-marker &
cmdline_pid=$!
"$binary" --iterations 1 --interval-ms 100 --limit 1000 --sort pid --batch --show-cmdline >"$temp_dir/cmdline.out" 2>"$temp_dir/cmdline.err"
grep -q 'cjtop-cmdline-marker' "$temp_dir/cmdline.out"
kill "$cmdline_pid" 2>/dev/null || true
wait "$cmdline_pid" 2>/dev/null || true
cmdline_pid=""
pass=$((pass + 1))

timeout 5s yes >/dev/null &
burner_pid=$!
"$binary" --iterations 1 --interval-ms 300 --limit 20 --sort cpu --batch >"$temp_dir/cpu.out" 2>"$temp_dir/cpu.err"
grep -q ' yes$' "$temp_dir/cpu.out"
awk '$6 == "yes" && $3 + 0 > 0 { found=1 } END { exit found ? 0 : 1 }' "$temp_dir/cpu.out"
kill "$burner_pid" 2>/dev/null || true
wait "$burner_pid" 2>/dev/null || true
burner_pid=""
pass=$((pass + 1))

(for _ in $(seq 1 300); do true & done; wait) &
churn_pid=$!
"$binary" --iterations 3 --interval-ms 100 --limit 5 --sort cpu --batch >"$temp_dir/churn.out" 2>"$temp_dir/churn.err"
wait "$churn_pid"
churn_pid=""
test "$(grep -c '^PID S CPU% MEM% RSS_KiB COMMAND$' "$temp_dir/churn.out")" -eq 3
pass=$((pass + 1))

echo "cjtop smoke tests passed: $pass"
