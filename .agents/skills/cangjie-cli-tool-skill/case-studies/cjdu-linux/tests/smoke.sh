#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
binary="$project_dir/target/release/bin/cjdu"
temp_dir=$(mktemp -d /tmp/cjdu-linux-smoke.XXXXXX)

cleanup() {
    chmod 700 "$temp_dir/partial/denied" "$temp_dir/denied-root" 2>/dev/null || true
    rm -rf "$temp_dir"
}
trap cleanup EXIT

passed=0
fail() {
    echo "FAIL: $1" >&2
    exit 1
}
pass() {
    passed=$((passed + 1))
}
run_cjdu() {
    set +e
    "$binary" "$@" >"$temp_dir/stdout" 2>"$temp_dir/stderr"
    run_code=$?
    set -e
    run_stdout=$(<"$temp_dir/stdout")
    run_stderr=$(<"$temp_dir/stderr")
}
assert_code() {
    [[ "$run_code" -eq "$1" ]] || fail "$2: exit=$run_code expected=$1"
}
assert_stdout() {
    [[ "$run_stdout" == "$1" ]] || fail "$2: stdout=[$run_stdout] expected=[$1]"
}
assert_stderr_empty() {
    [[ -z "$run_stderr" ]] || fail "$1: stderr=[$run_stderr]"
}

cd "$project_dir"
cjpm build -o cjdu >"$temp_dir/build.out" 2>"$temp_dir/build.err"
[[ ! -s "$temp_dir/build.err" ]] || fail "build wrote stderr"
[[ -x "$binary" ]] || fail "build did not produce executable"
pass

truncate -s 13 "$temp_dir/single.bin"
run_cjdu "$temp_dir/single.bin"
assert_code 0 "single file"
assert_stdout $'13\t'"$temp_dir/single.bin" "single file"
assert_stderr_empty "single file"
pass

mkdir "$temp_dir/empty"
run_cjdu "$temp_dir/empty"
assert_code 0 "empty directory"
assert_stdout $'0\t'"$temp_dir/empty" "empty directory"
assert_stderr_empty "empty directory"
pass

mkdir "$temp_dir/default"
truncate -s 5 "$temp_dir/default/item.bin"
(
    cd "$temp_dir/default"
    run_cjdu
    assert_code 0 "default path"
    assert_stdout $'5\t.' "default path"
    assert_stderr_empty "default path"
)
pass

mkdir -p "$temp_dir/tree/deep/中文目录"
truncate -s 3 "$temp_dir/tree/top.bin"
truncate -s 5 "$temp_dir/tree/.hidden.bin"
truncate -s 7 "$temp_dir/tree/deep/nested.bin"
truncate -s 11 "$temp_dir/tree/deep/中文目录/文件.bin"
run_cjdu "$temp_dir/tree"
assert_code 0 "recursive tree"
assert_stdout $'26\t'"$temp_dir/tree" "recursive tree"
assert_stderr_empty "recursive tree"
pass

deep_root="$temp_dir/deep-40"
mkdir "$deep_root"
deep_leaf="$deep_root"
for level in $(seq 1 40); do
    deep_leaf="$deep_leaf/d$level"
    mkdir "$deep_leaf"
done
truncate -s 6 "$deep_leaf/end.bin"
run_cjdu "$deep_root"
assert_code 0 "40-level tree"
assert_stdout $'6\t'"$deep_root" "40-level tree"
pass

mkdir "$temp_dir/hardlinks"
truncate -s 8 "$temp_dir/hardlinks/source.bin"
ln "$temp_dir/hardlinks/source.bin" "$temp_dir/hardlinks/alias.bin"
run_cjdu "$temp_dir/hardlinks"
assert_code 0 "hard links"
assert_stdout $'16\t'"$temp_dir/hardlinks" "hard links"
pass

mkdir "$temp_dir/link-target" "$temp_dir/link-root"
truncate -s 20 "$temp_dir/link-target/target.bin"
truncate -s 4 "$temp_dir/link-root/owned.bin"
ln -s "$temp_dir/link-target" "$temp_dir/link-root/directory-link"
ln -s "$temp_dir/link-target/target.bin" "$temp_dir/link-root/file-link"
run_cjdu "$temp_dir/link-root"
assert_code 0 "child symbolic links"
assert_stdout $'4\t'"$temp_dir/link-root" "child symbolic links"
pass

run_cjdu "$temp_dir/link-root/file-link"
assert_code 0 "root symbolic link"
assert_stdout $'0\t'"$temp_dir/link-root/file-link" "root symbolic link"
pass

run_cjdu "$temp_dir/missing"
assert_code 1 "missing path"
assert_stdout "" "missing path"
[[ "$run_stderr" == *"cannot inspect"* ]] || fail "missing path diagnostic"
pass

run_cjdu --help
assert_code 0 "help"
[[ "$run_stdout" == "Usage: cjdu [OPTIONS] [PATH]"$'\n'* ]] || fail "help stdout"
assert_stderr_empty "help"
pass

run_cjdu --version
assert_code 0 "version"
assert_stdout "cjdu 0.1.0" "version"
assert_stderr_empty "version"
pass

for invalid in unknown multiple help_version help_path human_version empty_argument; do
    case "$invalid" in
        unknown) args=(--unknown) ;;
        multiple) args=(first second) ;;
        help_version) args=(--help --version) ;;
        help_path) args=(--help path) ;;
        human_version) args=(-h --version) ;;
        empty_argument) args=("") ;;
    esac
    run_cjdu "${args[@]}"
    assert_code 2 "$invalid"
    assert_stdout "" "$invalid"
    [[ "$run_stderr" == *"argument error"* ]] || fail "$invalid diagnostic"
    pass
done

truncate -s 1536 "$temp_dir/human.bin"
run_cjdu -h "$temp_dir/human.bin"
assert_code 0 "human-readable"
assert_stdout $'1.5 KiB\t'"$temp_dir/human.bin" "human-readable"
pass

truncate -s 17 "$temp_dir/file with spaces.bin"
run_cjdu "$temp_dir/file with spaces.bin"
assert_code 0 "space path"
assert_stdout $'17\t'"$temp_dir/file with spaces.bin" "space path"
pass

mkdir "$temp_dir/dashed"
truncate -s 19 "$temp_dir/dashed/-leading.bin"
(
    cd "$temp_dir/dashed"
    run_cjdu -- -leading.bin
    assert_code 0 "double dash"
    assert_stdout $'19\t-leading.bin' "double dash"
)
pass

truncate -s 23 "$temp_dir/直接输入.bin"
run_cjdu "$temp_dir/直接输入.bin"
assert_code 0 "direct Unicode argv"
assert_stdout $'23\t'"$temp_dir/直接输入.bin" "direct Unicode argv"
pass

run_cjdu "$temp_dir/tree"
first_stdout=$run_stdout
first_code=$run_code
run_cjdu "$temp_dir/tree"
[[ "$run_stdout" == "$first_stdout" && "$run_code" -eq "$first_code" ]] || fail "repeat stability"
pass

mkdir -p "$temp_dir/partial/denied"
truncate -s 9 "$temp_dir/partial/visible.bin"
truncate -s 20 "$temp_dir/partial/denied/hidden.bin"
chmod 000 "$temp_dir/partial/denied"
run_cjdu "$temp_dir/partial"
assert_code 1 "partial scan"
assert_stdout $'9\t'"$temp_dir/partial" "partial scan"
[[ "$run_stderr" == *"scan incomplete: 1 item(s) failed"* ]] || fail "partial scan diagnostic"
pass

mkdir "$temp_dir/denied-root"
truncate -s 7 "$temp_dir/denied-root/file.bin"
chmod 000 "$temp_dir/denied-root"
run_cjdu "$temp_dir/denied-root"
assert_code 1 "denied root"
assert_stdout "" "denied root"
[[ "$run_stderr" == *"cannot inspect"* ]] || fail "denied root diagnostic"
pass

mkfifo "$temp_dir/sample.fifo"
run_cjdu "$temp_dir/sample.fifo"
assert_code 1 "FIFO"
assert_stdout "" "FIFO"
[[ "$run_stderr" == *"not a regular file, directory, or symbolic link"* ]] || fail "FIFO diagnostic"
pass

python3 -c 'import socket,sys; s=socket.socket(socket.AF_UNIX); s.bind(sys.argv[1]); s.close()' "$temp_dir/sample.socket"
run_cjdu "$temp_dir/sample.socket"
assert_code 1 "Unix socket"
assert_stdout "" "Unix socket"
pass

truncate -s 1048576 "$temp_dir/sparse.bin"
[[ "$(stat -c '%b' "$temp_dir/sparse.bin")" == 0 ]] || fail "sparse fixture is allocated"
run_cjdu "$temp_dir/sparse.bin"
assert_code 0 "sparse apparent size"
assert_stdout $'1048576\t'"$temp_dir/sparse.bin" "sparse apparent size"
pass

echo "cjdu Linux smoke tests passed: $passed"
