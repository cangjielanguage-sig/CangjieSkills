#!/usr/bin/env bash
set -euo pipefail

found=0
for process_dir in /proc/[0-9]*; do
    thread_count=$(find "$process_dir/task" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l)
    if [[ "$thread_count" -gt 3 && -r "$process_dir/schedstat" ]]; then
        leader_ns=$(awk '{print $1}' "$process_dir/schedstat")
        all_threads_ns=$(awk '{sum += $1} END {printf "%.0f", sum}' "$process_dir"/task/*/schedstat 2>/dev/null)
        printf 'pid=%s threads=%s leader_sched_ns=%s all_threads_ns=%s\n' \
            "${process_dir##*/}" "$thread_count" "$leader_ns" "$all_threads_ns"
        found=$((found + 1))
        if [[ "$found" -ge 5 ]]; then
            break
        fi
    fi
done

test "$found" -gt 0
