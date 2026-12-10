#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
binary="$project_dir/target/release/bin/cjdu"
temp_dir=$(mktemp -d /tmp/cjdu-linux-stress.XXXXXX)

cleanup() {
    rm -rf "$temp_dir"
}
trap cleanup EXIT

cd "$project_dir"
cjpm build -o cjdu >/dev/null

deep_root="$temp_dir/deep"
mkdir "$deep_root"
leaf="$deep_root"
for level in $(seq 1 80); do
    leaf="$leaf/d$level"
    mkdir "$leaf"
done
truncate -s 7 "$leaf/end.bin"
"$binary" "$deep_root" >"$temp_dir/deep.out" 2>"$temp_dir/deep.err"
grep -qx $'7\t'"$deep_root" "$temp_dir/deep.out"
[[ ! -s "$temp_dir/deep.err" ]]

wide_root="$temp_dir/wide"
mkdir "$wide_root"
for index in $(seq 1 5000); do
    printf x >"$wide_root/f$index"
done
"$binary" "$wide_root" >"$temp_dir/wide.out" 2>"$temp_dir/wide.err"
grep -qx $'5000\t'"$wide_root" "$temp_dir/wide.out"
[[ ! -s "$temp_dir/wide.err" ]]

echo "cjdu Linux stress tests passed: depth=80 files=5000"
