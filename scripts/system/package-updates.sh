#!/usr/bin/env bash

set -u

terminal_color() {
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
        printf '\033[%sm' "$1"
    fi
}

print_phase() {
    local title=$1 detail=${2:-}
    printf '\n'
    terminal_color '1;36'
    printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
    printf '  %s\n' "$title"
    terminal_color '0'
    [[ -z $detail ]] || printf '  %s\n' "$detail"
    terminal_color '1;36'
    printf '━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\n'
    terminal_color '0'
}

print_result() {
    local status=$1
    if [[ $status -eq 0 ]]; then
        terminal_color '1;32'
        printf '  ✓ %s\n' "${2:-Complete}"
    else
        terminal_color '1;31'
        printf '  ✗ %s (exit %s)\n' "${2:-Failed}" "$status"
    fi
    terminal_color '0'
}

print_update_table() {
    local columns=${COLUMNS:-} color=0
    if [[ ! $columns =~ ^[0-9]+$ ]]; then
        columns=$(tput cols 2>/dev/null) || columns=80
    fi
    [[ $columns =~ ^[0-9]+$ ]] || columns=80
    if [[ -t 1 && ${TERM:-dumb} != dumb ]]; then
        color=1
    fi
    awk -F '\t' -v bytes="${3:-0}" -v title="${4:-Packages}" -v columns="$columns" -v color="$color" '
        function paint(text, shade) {
            return color ? sprintf("%c[%sm%s%c[0m", 27, shade, text, 27) : text
        }
        function border(    column, character, line) {
            line = "+"
            for (column = 1; column <= column_count; column++) {
                for (character = 0; character < widths[column] + 2; character++) line = line "-"
                line = line "+"
            }
            print paint(line, "36")
        }
        function row(first, second, third, fourth, header,    column, offset, height, needed, chunk) {
            cells[1] = first; cells[2] = second; cells[3] = third; cells[4] = fourth
            height = 1
            for (column = 1; column <= column_count; column++) {
                needed = int((length(cells[column]) + widths[column] - 1) / widths[column])
                if (needed > height) height = needed
            }
            for (offset = 0; offset < height; offset++) {
                printf "%s", paint("|", "36")
                for (column = 1; column <= column_count; column++) {
                    chunk = substr(cells[column], offset * widths[column] + 1, widths[column])
                    printf " %s %s", paint(sprintf("%-*s", widths[column], chunk), header ? "1;36" : shades[column]), paint("|", "36")
                }
                printf "\n"
            }
        }
        BEGIN {
            if (columns > 140) columns = 140
            if (columns < 24) columns = 24
            compact = columns < 76
            if (compact) {
                column_count = 2
                widths[1] = 9; widths[2] = columns - 16
            } else {
                column_count = 4
                widths[2] = widths[3] = int((columns - 13) * 0.23)
                widths[4] = 12
                widths[1] = columns - 13 - widths[2] - widths[3] - widths[4]
            }
            shades[1] = "1;37"; shades[2] = "37"; shades[3] = "1;32"; shades[4] = "33"
        }
        FILENAME == ARGV[1] { installed[$1] = $2; next }
        {
            count++
            names[count] = $1
            previous[count] = installed[$1] != "" ? installed[$1] : "--"
            versions[count] = $2 != "" ? $2 : "Unknown"
            sizes[count] = $3 != "" ? $3 : "Unknown"
            if (bytes) {
                total += $3
                sizes[count] = sprintf("%.2f MiB", $3 / 1048576)
            }
        }
        END {
            printf "\n%s %s\n", paint(title, "1;36"), paint("(" count ")", "37")
            if (!count) {
                print paint("No pending updates.", "32")
                exit
            }
            border()
            if (!compact) {
                row("Package", "Installed", "Available", bytes ? "Archive size" : "Download", 1)
                border()
            }
            for (entry = 1; entry <= count; entry++) {
                if (compact) {
                    shades[2] = "1;37"; row("Package", names[entry], "", "", 0)
                    shades[2] = "37"; row("Installed", previous[entry], "", "", 0)
                    shades[2] = "1;32"; row("Available", versions[entry], "", "", 0)
                    shades[2] = "33"; row("Size", sizes[entry], "", "", 0)
                } else row(names[entry], previous[entry], versions[entry], sizes[entry], 0)
                border()
            }
            if (bytes) printf "%s %s\n", paint("Archive total:", "1;37"), paint(sprintf("%.2f MiB", total / 1048576), "1;33")
        }
    ' "$1" "$2"
}

preview_updates() {
    local work_dir=$1
    local status scope
    local -a database_args=()
    printf 'Checking updates before authentication...\n'
    if command -v checkupdates >/dev/null 2>&1; then
        CHECKUPDATES_DB="$work_dir/db" timeout 60 checkupdates --nocolor >"$work_dir/checkupdates"
        status=$?
        if [[ $status -ne 0 && $status -ne 2 ]]; then
            printf 'Could not refresh the update preview. Try again later.\n' >&2
            return 1
        fi
        database_args=(--dbpath "$work_dir/db")
    else
        printf 'checkupdates is unavailable; preview uses the existing repository database.\n'
    fi

    pacman -Q >"$work_dir/installed-raw" || return 1
    awk '{ print $1 "\t" $2 }' "$work_dir/installed-raw" >"$work_dir/installed"
    pacman "${database_args[@]}" -Supdd --color never --print-format $'%n\t%v\t%s' >"$work_dir/pending" || return 1
    print_update_table "$work_dir/installed" "$work_dir/pending" 1 'Repository'
    printf 'Preview only: dependencies and final download totals are checked before installation.\n'
    printf 'Cached packages may reduce the actual download.\n'

    timeout 60 yay -Qua --color never >"$work_dir/aur" 2>"$work_dir/aur-error"
    status=$?
    if [[ $status -ne 0 ]] && ! [[ $status -eq 1 && ! -s $work_dir/aur && ! -s $work_dir/aur-error ]]; then
        cat "$work_dir/aur-error" >&2
        printf 'Could not check AUR updates.\n' >&2
        return 1
    fi
    awk '$3 == "->" { print $1 "\t" $4 "\tUnknown" }' "$work_dir/aur" >"$work_dir/pending"
    print_update_table "$work_dir/installed" "$work_dir/pending" 0 'AUR'
    printf 'AUR source/build download sizes are not known in advance.\n'

    if [[ -x /usr/bin/flatpak ]]; then
        for scope in user system; do
            timeout 60 /usr/bin/flatpak list "--$scope" --columns=ref,version >"$work_dir/installed" || return 1
            timeout 60 /usr/bin/flatpak remote-ls "--$scope" --updates --columns=ref,version,download-size >"$work_dir/pending" || return 1
            print_update_table "$work_dir/installed" "$work_dir/pending" 0 "Flatpak / $scope"
        done
        printf 'Flatpak sizes are estimates; some runtimes do not publish an app version.\n'
    fi
}

upgrade_packages() (
    local result_file=${1:-}
    if [[ -z $result_file ]]; then
        printf 'Missing upgrade result path.\n' >&2
        return 2
    fi

    local work_dir= pacman_config= answer= result=0
    printf 'started\n' >"$result_file" || return 1
    trap 'exit_code=$?; [[ -z $work_dir ]] || rm -rf -- "$work_dir"; printf "%s\n" "$exit_code" >"$result_file" 2>/dev/null || true' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    work_dir=$(mktemp -d /tmp/sownteeshell-update.XXXXXX) || return 1
    pacman_config="$work_dir/pacman.conf"
    printf '[options]\nColor\nVerbosePkgLists\nInclude = /etc/pacman.conf\n' >"$pacman_config" || return 1

    preview_updates "$work_dir"
    result=$?
    if [[ $result -eq 0 ]]; then
        printf '\nContinue to authentication and upgrade? [y/N] '
        read -r answer || answer=
        if [[ $answer != [yY] && $answer != [yY][eE][sS] ]]; then
            printf 'Cancelled. No packages were changed.\n'
            return 0
        fi
        sudo -v
        result=$?
    fi
    if [[ $result -eq 0 ]]; then
        print_phase 'Installing repository and AUR packages' 'Pacman will show the detailed package table and progress.'
        yay --config "$pacman_config" --sudo /usr/bin/sudo --sudoloop -Syu \
            --answerclean None --answerdiff None --answeredit None
        result=$?
    fi

    if [[ $result -eq 0 && -x /usr/bin/flatpak ]]; then
        print_phase 'Updating Flatpak applications' 'User installation'
        /usr/bin/flatpak update --user
        result=$?
    fi
    if [[ $result -eq 0 && -x /usr/bin/flatpak ]]; then
        print_phase 'Updating Flatpak applications' 'System installation'
        sudo /usr/bin/flatpak update --system
        result=$?
    fi

    printf '%s\n' "$result" >"$result_file"
    print_phase 'Update finished'
    if [[ $result -eq 0 ]]; then
        print_result "$result" 'All updates completed successfully.'
    else
        print_result "$result" 'The update process stopped.'
    fi
    printf '\nPress any key to close…'
    read -r -s -n 1
    return "$result"
)

case ${1:-} in
upgrade)
    upgrade_packages "${2:-}"
    ;;
*)
    printf 'Usage: %s upgrade RESULT_FILE\n' "$0" >&2
    exit 2
    ;;
esac
