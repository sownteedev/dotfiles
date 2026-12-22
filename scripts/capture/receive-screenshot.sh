#!/usr/bin/env bash
set -euo pipefail
umask 077
trap 'exit 1' ERR

request=${1:?Missing capture request}
action=${2:-default}
case "$action" in
    copy) wl-copy --type image/png; exit 0 ;;
    save|default) ;;
    *) exit 1 ;;
esac

shell_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
policy=$(umbriel config dump --json </dev/null | jq -e -r '
    .effective.screenshot
    | select((.save_to_file | type) == "boolean" and (.copy_to_clipboard | type) == "boolean")
    | select((.path | type) == "string" and (.path | length) > 0 and (.path | test("[\r\n]") | not))
    | .save_to_file, .copy_to_clipboard, .path')
mapfile -t options <<< "$policy"
if [[ $action == save ]]; then
    options[0]=true
fi
name=$(date "+${options[2]}")
case "$name" in
    '~/'*) name="$HOME/${name:2}" ;;
    /*) ;;
    *) name="$PWD/$name" ;;
esac
[[ $name != */ ]]
directory=$(dirname -- "$name")
storage=${XDG_RUNTIME_DIR:?}/sownteeshell
if [[ ${options[0]} == true ]]; then
    storage=$directory
fi
mkdir -p -- "$storage"
image=$(mktemp --suffix=.png -- "$storage/.capture-XXXXXXXX")
trap 'rm -f -- "$image"' EXIT
cat > "$image"
[[ $(head -c 8 -- "$image" | od -An -tx1 -v) == ' 89 50 4e 47 0d 0a 1a 0a' ]]
[[ $(tail -c 8 -- "$image" | od -An -tx1 -v) == ' 49 45 4e 44 ae 42 60 82' ]]

if [[ ${options[0]} == true ]]; then
    candidate=$name
    extension=
    if [[ ${name##*/} == ?*.* ]]; then
        extension=.${name##*.}
    fi
    for ((index = 1; index <= 1000; ++index)); do
        if ln -T -- "$image" "$candidate" 2>/dev/null; then
            break
        fi
        [[ -e $candidate || -L $candidate ]] || exit 1
        candidate="${name%"$extension"}-$index$extension"
    done
    ((index <= 1000)) || exit 1
    rm -f -- "$image"
    trap - EXIT
    image=$candidate
fi

if [[ $action == save ]]; then
    exit 0
fi
accepted=$(quickshell ipc -p "$shell_root/shell.qml" call capture receiveScreenshot "$request" "$image" "$directory" "${options[0]}" "${options[1]}")
[[ $accepted == true ]]
trap - EXIT
