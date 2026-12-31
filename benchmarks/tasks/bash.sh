#!/usr/bin/env bash
set -eu
export LC_ALL=C
case "$BENCH_TASK" in
    read|missing)
        if [[ ! -f "input/hello world.txt" ]]; then
            printf '%s\n' 'missing input' >&2
            exit 1
        fi
        cat "input/hello world.txt" >out ;;
    json) jq '.build = 7' input/config.json >out ;;
    inventory)
        shopt -s dotglob nullglob
        for path in input/*; do printf '%s\n' "${path##*/}"; done >out ;;
    child)
        status=0
        message=$("$BENCH_PY" -I -S input/child.py 'two words' '$(literal)' 2>&1 >/dev/null) || status=$?
        printf '%d:%s\n' "$status" "$message" >out ;;
esac
