#!/usr/bin/env bash
set -euo pipefail
umask 077

request=${1:?Missing capture request}
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
sources=$script_dir/../../backend/native/umbriel
protocol=$sources/umbriel-screen-capture-v1.xml
cache=${XDG_CACHE_HOME:-$HOME/.cache}/sownteeshell
binary=$cache/umbriel-region-capture

if [[ ! -x $binary || $sources/region_capture.c -nt $binary || $protocol -nt $binary || ${BASH_SOURCE[0]} -nt $binary ]]; then
    mkdir -p "$cache" || exit 69
    build=$(mktemp -d "$cache/.build-capture.XXXXXXXX") || exit 69
    trap 'rm -rf -- "$build"' EXIT
    wayland-scanner client-header "$protocol" "$build/capture-client.h" || exit 69
    wayland-scanner private-code "$protocol" "$build/capture-protocol.c" || exit 69
    protocols=$(pkg-config --variable=pkgdatadir wayland-protocols) || exit 69
    wayland-scanner private-code "$protocols/staging/ext-foreign-toplevel-list/ext-foreign-toplevel-list-v1.xml" \
        "$build/foreign-toplevel.c" || exit 69
    flags=$(pkg-config --cflags --libs wayland-client libpng) || exit 69
    read -r -a flags <<< "$flags"
    cc -std=c11 -O2 -I"$build" "$sources/region_capture.c" "$build/capture-protocol.c" \
        "$build/foreign-toplevel.c" -o "$build/capture" "${flags[@]}" || exit 69
    mv -f -- "$build/capture" "$binary" || exit 69
    rm -rf -- "$build"
    trap - EXIT
fi

if [[ $request == --probe ]]; then
    exec "$binary" --probe
fi
policy=$(umbriel config dump --json | jq -er '
    .effective.screenshot
    | select((.confirm_region | type) == "boolean" and (.freeze_screen | type) == "boolean")
    | [.confirm_region, .freeze_screen] + (
        if .region_modifier == null then []
        else
            .region_modifier as $key
            | (["none", "super", "ctrl", "alt", "shift", "space"] | index($key)) as $modifier
            | select($modifier != null and (.region_border_width | type) == "number" and
                     (.region_dim_opacity | type) == "number" and (.show_region_hint | type) == "boolean" and
                     (.show_region_dimensions | type) == "boolean")
            | [$modifier, .region_border_width, .region_dim_opacity, .show_region_hint, .show_region_dimensions]
        end)
    | .[] | tostring') || exit 69
mapfile -t options <<< "$policy"
exec "$binary" "$script_dir/receive-screenshot.sh" "$request" "${options[@]}"
