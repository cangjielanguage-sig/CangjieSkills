#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
binary="${1:-$project_dir/target/release/bin/cjdu}"
temp_dir=$(mktemp -d /tmp/cjdu-linux-runtime.XXXXXX)

cleanup() {
    rm -rf "$temp_dir"
}
trap cleanup EXIT

"$binary" --version >"$temp_dir/with-runtime.out" 2>"$temp_dir/with-runtime.err"
grep -qx 'cjdu 0.1.0' "$temp_dir/with-runtime.out"
[[ ! -s "$temp_dir/with-runtime.err" ]]

set +e
env -u LD_LIBRARY_PATH -u CANGJIE_HOME "$binary" --version >"$temp_dir/without-runtime.out" 2>"$temp_dir/without-runtime.err"
without_runtime_code=$?
set -e
[[ "$without_runtime_code" -ne 0 ]]
[[ ! -s "$temp_dir/without-runtime.out" ]]
grep -Eq 'libcangjie-runtime\.so|shared librar' "$temp_dir/without-runtime.err"

echo "cjdu Linux runtime prerequisite verified: missing-runtime exit=$without_runtime_code"
