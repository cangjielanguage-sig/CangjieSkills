#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
binary="$project_dir/target/release/bin/cjdu"
temp_dir=$(mktemp -d /tmp/cjdu-linux-fs-probe.XXXXXX)

cleanup() {
    chmod 700 "$temp_dir/locked-root" "$temp_dir/partial/locked" 2>/dev/null || true
    rm -rf "$temp_dir"
}
trap cleanup EXIT

pass=0
expect_line() {
    local expected=$1
    shift
    local actual
    actual=$("$@")
    [[ "$actual" == "$expected" ]]
    pass=$((pass + 1))
}

truncate -s 1536 "$temp_dir/regular.bin"
expect_line $'1536\t'"$temp_dir/regular.bin" "$binary" "$temp_dir/regular.bin"

truncate -s 1048576 "$temp_dir/sparse.bin"
[[ "$(stat -c '%s' "$temp_dir/sparse.bin")" == 1048576 ]]
[[ "$(stat -c '%b' "$temp_dir/sparse.bin")" == 0 ]]
expect_line $'1048576\t'"$temp_dir/sparse.bin" "$binary" "$temp_dir/sparse.bin"

mkdir -p "$temp_dir/tree/sub"
truncate -s 100 "$temp_dir/tree/a.bin"
truncate -s 23 "$temp_dir/tree/.hidden"
truncate -s 77 "$temp_dir/tree/sub/b.bin"
expect_line $'200\t'"$temp_dir/tree" "$binary" "$temp_dir/tree"

ln -s "$temp_dir/regular.bin" "$temp_dir/file-link"
ln -s "$temp_dir/tree" "$temp_dir/directory-link"
expect_line $'0\t'"$temp_dir/file-link" "$binary" "$temp_dir/file-link"
expect_line $'0\t'"$temp_dir/directory-link" "$binary" "$temp_dir/directory-link"

mkdir "$temp_dir/link-tree"
truncate -s 10 "$temp_dir/link-tree/owned.bin"
ln -s "$temp_dir/regular.bin" "$temp_dir/link-tree/external-link"
expect_line $'10\t'"$temp_dir/link-tree" "$binary" "$temp_dir/link-tree"

mkdir "$temp_dir/hardlinks"
truncate -s 321 "$temp_dir/hardlinks/original.bin"
ln "$temp_dir/hardlinks/original.bin" "$temp_dir/hardlinks/second-name.bin"
expect_line $'642\t'"$temp_dir/hardlinks" "$binary" "$temp_dir/hardlinks"

mkdir "$temp_dir/空 格目录"
truncate -s 88 "$temp_dir/空 格目录/文件.bin"
expect_line $'88\t'"$temp_dir/空 格目录" "$binary" "$temp_dir/空 格目录"

mkdir "$temp_dir/dashed"
truncate -s 41 "$temp_dir/dashed/-input"
(
    cd "$temp_dir/dashed"
    expect_line $'41\t-input' "$binary" -- -input
)

mkfifo "$temp_dir/sample.fifo"
set +e
"$binary" "$temp_dir/sample.fifo" >"$temp_dir/fifo.out" 2>"$temp_dir/fifo.err"
fifo_code=$?
set -e
[[ "$fifo_code" -eq 1 ]]
[[ ! -s "$temp_dir/fifo.out" ]]
grep -q 'not a regular file, directory, or symbolic link' "$temp_dir/fifo.err"
pass=$((pass + 1))

python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.close()' "$temp_dir/sample.socket"
set +e
"$binary" "$temp_dir/sample.socket" >"$temp_dir/socket.out" 2>"$temp_dir/socket.err"
socket_code=$?
set -e
[[ "$socket_code" -eq 1 ]]
[[ ! -s "$temp_dir/socket.out" ]]
grep -q 'not a regular file, directory, or symbolic link' "$temp_dir/socket.err"
pass=$((pass + 1))

mkdir -p "$temp_dir/partial/locked"
truncate -s 10 "$temp_dir/partial/readable.bin"
truncate -s 20 "$temp_dir/partial/locked/hidden.bin"
chmod 000 "$temp_dir/partial/locked"
set +e
"$binary" "$temp_dir/partial" >"$temp_dir/partial.out" 2>"$temp_dir/partial.err"
partial_code=$?
set -e
[[ "$partial_code" -eq 1 ]]
grep -qx $'10\t'"$temp_dir/partial" "$temp_dir/partial.out"
grep -q 'scan incomplete: 1 item(s) failed' "$temp_dir/partial.err"
pass=$((pass + 1))

mkdir "$temp_dir/locked-root"
truncate -s 10 "$temp_dir/locked-root/file.bin"
chmod 000 "$temp_dir/locked-root"
set +e
"$binary" "$temp_dir/locked-root" >"$temp_dir/root.out" 2>"$temp_dir/root.err"
root_code=$?
set -e
[[ "$root_code" -eq 1 ]]
[[ ! -s "$temp_dir/root.out" ]]
grep -q "cannot inspect" "$temp_dir/root.err"
pass=$((pass + 1))

echo "cjdu Linux filesystem probes passed: $pass"
