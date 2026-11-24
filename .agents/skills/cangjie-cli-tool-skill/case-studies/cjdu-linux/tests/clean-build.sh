#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
temp_dir=$(mktemp -d /tmp/cjdu-linux-clean-build.XXXXXX)

cleanup() {
    rm -rf "$temp_dir"
}
trap cleanup EXIT

cp "$project_dir/cjpm.toml" "$project_dir/cjpm.lock" "$temp_dir/"
cp -R "$project_dir/src" "$temp_dir/src"
cd "$temp_dir"
cjpm build -o cjdu
cjpm test >/dev/null
[[ "$(./target/release/bin/cjdu --version)" == "cjdu 0.1.0" ]]

echo "cjdu Linux clean-source build passed"
