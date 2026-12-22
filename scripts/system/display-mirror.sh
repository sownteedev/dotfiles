#!/usr/bin/env bash
set -u

source_output="${1:-}"
scaling="${2:-fit}"
shift 2 || true

if [[ -z "$source_output" || "$#" -eq 0 || ( "$scaling" != fit && "$scaling" != cover ) ]] || ! command -v wl-mirror >/dev/null 2>&1; then
    exit 2
fi

declare -A targets=()

cleanup() {
    trap - TERM INT EXIT
    for pid in "${!targets[@]}"; do
        kill "$pid" 2>/dev/null || true
    done
    wait 2>/dev/null || true
}

trap cleanup EXIT
trap 'exit 0' TERM INT

for target_output in "$@"; do
    wl-mirror --fullscreen-output "$target_output" \
        --scaling "$scaling" \
        --title "SownteeShell Mirror — $target_output" \
        "$source_output" >/dev/null &
    targets[$!]="$target_output"
done

while ((${#targets[@]})); do
    wait -n -p finished "${!targets[@]}"
    status=$?
    [[ -n ${finished:-} ]] || exit "$status"
    target_output=${targets[$finished]}
    unset 'targets[$finished]'
    ((${#targets[@]})) || exit "$status"
    printf '%s\n' "$target_output"
done
