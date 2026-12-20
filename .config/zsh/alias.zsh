typeset -gi _NVM_LOADED=0

_load_nvm() {
	emulate -L zsh

	local init_file="/usr/share/nvm/init-nvm.sh"

	(( _NVM_LOADED )) && return 0
	[[ -r "$init_file" ]] || {
		print -u2 "nvm: cannot read $init_file"
		return 1
	}

	unset NPM_CONFIG_PREFIX npm_config_prefix
	unfunction nvm 2>/dev/null || true
	source "$init_file" || return
	typeset -gi _NVM_LOADED=1
}

nvm() {
	_load_nvm || return
	nvm "$@"
}

usenode() {
	emulate -L zsh

	local -a use_args
	local target="${1:-}"

	_load_nvm || return

	case "$target" in
		lts)
			shift
			use_args=(--lts "$@")
			;;
		latest)
			shift
			use_args=(node "$@")
			;;
		*)
			use_args=("$@")
			;;
	esac

	nvm use --delete-prefix "${use_args[@]}" || return
	if [[ "$target" == system ]]; then
		typeset -gx NPM_CONFIG_PREFIX="$HOME/.local"
	else
		unset NPM_CONFIG_PREFIX npm_config_prefix
	fi
	typeset -g _prompt_last_project_dir=''
}

# claude_execute: Generate exact shell command from natural language; reasoning off; auto-executes; globbing disabled
claude_execute() {
	emulate -L zsh
	setopt NO_GLOB
	local query="$*"
	local prompt="You are a command line expert. The user wants to run a command but they don't know how. Here is what they asked: ${query}. Return ONLY the exact shell command needed. Do not prepend with an explanation, no markdown, no code blocks - just return the raw command you think will solve their query."
	local cmd
	# use Claude Code
	cmd=$(claude --dangerously-skip-permissions --disallowedTools "Bash(*)" --model default -p "$prompt" --output-format text | tr -d '\000-\037' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
	# use Gemini CLI
	if [[ -z "$cmd" ]]; then
		echo "claude_execute: No command found"
		return 1
	fi
	echo -e "$ \033[0;36m$cmd\033[0m"
	eval "$cmd"
}
alias ce="noglob claude_execute"

alias ll="eza --all --long --icons=auto --group --git"
alias ls="eza --icons=auto"

alias fzf="fzf --layout=reverse --prompt ' ' --pointer '=>' --preview='less {}' --bind shift-up:preview-page-up,shift-down:preview-page-down"

alias ..='cd ../'
alias ...='cd ../../'
alias ....='cd ../../../'
alias .....='cd ../../../../'
alias ......='cd ../../../../../'

alias rm='rm -i'
alias cp='cp -i'
alias mv='mv -i'

alias dotpush='git add . && git commit -m ":>" && git push'
alias syncfont='sudo fc-cache -fv'

alias winboot='sudo efibootmgr --bootnext 0005 && systemctl reboot'

cleanarch() {
    local root_device home_device available_value reclaimed_human
    local -i available_before=0 available_after=0 reclaimed_kib=0

    root_device=$(command stat -c '%d' / 2>/dev/null)
    home_device=$(command stat -c '%d' "$HOME" 2>/dev/null)

    available_value=$(command df -Pk / 2>/dev/null | awk 'NR == 2 { print $4 }')
    [[ "$available_value" == <-> ]] && (( available_before += available_value ))

    if [[ -n "$home_device" && "$home_device" != "$root_device" ]]; then
        available_value=$(command df -Pk "$HOME" 2>/dev/null | awk 'NR == 2 { print $4 }')
        [[ "$available_value" == <-> ]] && (( available_before += available_value ))
    fi

    print -r -- "Removing orphan packages..."

    local -a orphans
    orphans=(${(f)"$(pacman -Qtdq 2>/dev/null)"})

    if (( ${#orphans[@]} )); then
        print -r -- "Orphan packages:"
        print -l -- "${orphans[@]}"

        sudo pacman -Rns -- "${orphans[@]}" || return 1
    else
        print -r -- "No orphan packages."
    fi

    print -r -- "Cleaning package caches..."
    sudo paccache -rk2 || return 1
    sudo paccache -ruk0 || return 1

    print -r -- "Cleaning AUR cache..."
    yay -Sc --aur || return 1

    if (( $+commands[flatpak] )); then
        print -r -- "Removing unused Flatpak runtimes..."
        flatpak uninstall --unused -y || return 1
    fi

    print -r -- "Cleaning old journal logs..."
    sudo journalctl --rotate --vacuum-time=14d || return 1

    available_value=$(command df -Pk / 2>/dev/null | awk 'NR == 2 { print $4 }')
    [[ "$available_value" == <-> ]] && (( available_after += available_value ))

    if [[ -n "$home_device" && "$home_device" != "$root_device" ]]; then
        available_value=$(command df -Pk "$HOME" 2>/dev/null | awk 'NR == 2 { print $4 }')
        [[ "$available_value" == <-> ]] && (( available_after += available_value ))
    fi

    (( reclaimed_kib = available_after - available_before ))
    if (( reclaimed_kib > 0 )); then
        if (( $+commands[numfmt] )); then
            reclaimed_human=$(numfmt --from-unit=1024 --to=iec-i --suffix=B "$reclaimed_kib")
        else
            reclaimed_human="${reclaimed_kib} KiB"
        fi
    else
        reclaimed_human="0 B"
    fi

    print -r -- "Arch cleanup completed."
    print -r -- "Disk space reclaimed: $reclaimed_human"
}

bindkey '^e' "autosuggest-accept"

if command -v thefuck >/dev/null 2>&1; then
    eval $(thefuck --alias)
fi

# vim:ft=zsh
