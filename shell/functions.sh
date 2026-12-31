# shellcheck shell=bash
# =============================================================================
# SCRIPT INFORMATION
# =============================================================================
# File Name    : functions.sh
# Description  : Validated, on-demand helpers shared by Bash and Zsh
#
# Author       : Nick Southorn
# Created      : 2026-12-30
# Version      : 2.4.0
# Last Updated : 2026-12-31
#
# =============================================================================
# ENVIRONMENT & DEPENDENCIES
# =============================================================================
# Language     : Shell syntax shared by Bash and Zsh
# Runtime      : Bash 4.2+ or Zsh 5+
# Platform     : Linux; capabilities are detected instead of assuming a distro
# Dependencies : Optional tools are checked when their helper is called;
#                see README.md for the per-function requirements.
# Permissions  : User access; no automatic privilege escalation
#
# =============================================================================
# DESCRIPTION
# =============================================================================
# Provide directory, network, archive, history, file and update conveniences.
# Loading this file performs no external commands, network requests or changes.
# Backups never overwrite a previous backup. Extraction uses a separate directory
# per archive, but is not a sandbox: extract only archives from trusted sources.
# Administrator diagnostics are read-only and never elevate privileges.
# buildrun is an explicit execution helper with private logs and exit reporting.
#
# =============================================================================
# USAGE
# =============================================================================
# Syntax:
#   . "$HOME/.config/dotfiles/functions.sh"
# Arguments:
#   Call an individual helper with its documented arguments below
# Examples:
#   lbkp "notes with spaces.txt"
#   extract -C "$HOME/Downloads" archive.tar.gz
#   showIPS --public
#   jobs=$(buildjobs) && buildrun make -j"$jobs"
# Input        : Explicit function arguments and optional shell history
# Output       : Console reports, requested files/queries and private build logs
# Exit Status  : 0 success, nonzero invalid input or failed operation
#
# =============================================================================
# CHANGE HISTORY
# =============================================================================
# Version  Date        Author          Description
# -------  ----------  --------------  ---------------------------------------
# 2.4.0    2026-12-31  Nick Southorn   Add shared, sanitised shell prompt details
# 2.3.0    2026-12-30  Nick Southorn   Add logged builds, resource estimates and container reports
# 2.2.0    2026-12-30  Nick Southorn   Add application, compiler and container diagnostics
# 2.1.0    2026-12-30  Nick Southorn   Add terminal, port and file-search helpers
# 2.0.0    2026-12-30  Nick Southorn   Validate and share legacy helper functions
#
# =============================================================================

# Render bounded prompt data without interpreting repository or environment text.
dotfiles_prompt_info() {
    local LC_ALL=C exit_code=$1 user host prompt_path suffix='' git_check git_output line branch='' oid='' ahead='' behind=''
    local modified=0 untracked=0 budget identity_budget host_budget user_budget cols=${COLUMNS:-80} venv=''
    user=${USER:-unknown}
    host=${HOSTNAME:-${HOST:-unknown}}
    host=${host%%.*}
    user=${user//[![:print:]]/?}
    host=${host//[![:print:]]/?}
    user=${user:0:24}
    host=${host:0:24}
    prompt_path=${PWD:-?}
    if [ -n "${HOME-}" ]; then
        # Display a literal tilde in place of HOME.
        # shellcheck disable=SC2088
        case $prompt_path in
            "$HOME") prompt_path='~' ;;
            "$HOME"/*) prompt_path="~/${prompt_path#"$HOME"/}" ;;
        esac
    fi
    prompt_path=${prompt_path//[![:print:]]/?}
    if [ -n "${VIRTUAL_ENV-}" ]; then
        venv=${VIRTUAL_ENV%/}
        venv=${venv##*/}
        venv=${venv//[![:print:]]/?}
        suffix=" venv:${venv:0:24}"
    fi
    if command -v git >/dev/null 2>&1; then
        git_check=$(command git rev-parse --is-inside-work-tree 2>&1) || {
            case $git_check in
                'fatal: not a git repository'*) git_check=not-repo ;;
                *) git_check=unavailable ;;
            esac
        }
        if [ "$git_check" = true ] &&
            git_output=$(GIT_OPTIONAL_LOCKS=0 command git -c core.fsmonitor=false status --porcelain=v2 --branch --untracked-files=normal 2>/dev/null); then
            while IFS= read -r line; do
                case $line in
                    '# branch.head '*) branch=${line#\# branch.head } ;;
                    '# branch.oid '*) oid=${line#\# branch.oid } ;;
                    '# branch.ab '*)
                        ahead=${line#\# branch.ab +}
                        behind=${ahead#* -}
                        ahead=${ahead%% *}
                        ;;
                    '1 '* | '2 '* | 'u '*) modified=1 ;;
                    '? '*) untracked=1 ;;
                esac
            done <<<"$git_output"
            if [ "$branch" = '(detached)' ]; then branch="detached:${oid:0:8}"; fi
            if [ -z "$branch" ]; then branch=unavailable; fi
            branch=${branch//[![:print:]]/?}
            suffix="$suffix git:${branch:0:24}"
            [ "$modified" -eq 0 ] || suffix="$suffix *"
            [ "$untracked" -eq 0 ] || suffix="$suffix ?"
            case $ahead in '' | 0 | *[!0-9]*) ;; *) suffix="$suffix ahead:$ahead" ;; esac
            case $behind in '' | 0 | *[!0-9]*) ;; *) suffix="$suffix behind:$behind" ;; esac
        elif [[ $git_check != false && $git_check != not-repo ]]; then
            suffix="$suffix git:unavailable"
        fi
    fi
    [ "${EUID:-$(id -u)}" -ne 0 ] || suffix="$suffix ROOT"
    [ -z "${SSH_CONNECTION-}${SSH_CLIENT-}" ] || suffix="$suffix SSH"
    [ "$exit_code" -eq 0 ] || suffix="$suffix exit:$exit_code"
    case $cols in '' | *[!0-9]*) cols=80 ;; esac
    [ "${#cols}" -le 5 ] || cols=80
    cols=$((10#$cols))
    identity_budget=$((cols - 19 - ${#suffix}))
    [ "$identity_budget" -ge 2 ] || identity_budget=2
    if [ "$((${#user} + ${#host}))" -gt "$identity_budget" ]; then
        host_budget=$((identity_budget - ${#user}))
        [ "$host_budget" -ge 4 ] || host_budget=4
        if [ "${#host}" -gt "$host_budget" ]; then host="${host:0:$((host_budget - 1))}~"; fi
        user_budget=$((identity_budget - ${#host}))
        [ "$user_budget" -ge 1 ] || user_budget=1
        if [ "${#user}" -gt "$user_budget" ]; then user=${user:0:$user_budget}; fi
    fi
    budget=$((cols - 11 - ${#user} - ${#host} - ${#suffix}))
    [ "$budget" -ge 8 ] || budget=8
    if [ "${#prompt_path}" -gt "$budget" ]; then
        budget=$((budget - 3))
        prompt_path="...${prompt_path: -$budget}"
    fi
    printf '%s@%s %s%s' "$user" "$host" "$prompt_path" "$suffix"
}

# Report a missing optional tool only when its function is actually requested.
dotfiles_require() {
    command -v "$1" >/dev/null 2>&1 || {
        printf 'dotfiles: required command not found: %s\n' "$1" >&2
        return 1
    }
}

# Require a positive bounded decimal count without interpreting shell arithmetic.
dotfiles_count() {
    case ${1-} in '' | *[!0-9]*) return 1 ;; esac
    [ "${#1}" -le 6 ] && [ "$1" -gt 0 ] && [ "$1" -le "${2:-65536}" ]
}

# Print N uppercase sample characters; not intended for secrets or passwords.
genRandomText() {
    if [ "$#" -ne 1 ] || ! dotfiles_count "$1" 65536; then
        printf 'Usage: genRandomText COUNT (1..65536)\n' >&2
        return 2
    fi
    local n=$((10#$1)) value alphabet=ABCDEFGHIJKLMNOPQRSTUVWXYZ
    while [ "$n" -gt 0 ]; do
        value=$((RANDOM % 26))
        printf '%s' "${alphabet:$value:1}"
        n=$((n - 1))
    done
    printf '\n'
}

# Return what percentage PART is of TOTAL; reject a zero denominator.
wpoxiy() {
    [ "$#" -eq 2 ] || {
        printf 'Usage: wpoxiy TOTAL PART\n' >&2
        return 2
    }
    awk -v total="$1" -v part="$2" 'BEGIN {
        number = "^-?[0-9]+([.][0-9]+)?$"
        if (total !~ number || part !~ number || total + 0 == 0) exit 2
        printf "%.2f%%\n", part * 100 / total
    }' || {
        printf 'dotfiles: provide numeric TOTAL (nonzero) and PART\n' >&2
        return 2
    }
}

# List a portable baseline of block-device columns, with a simpler fallback.
showBlk() {
    dotfiles_require lsblk || return 1
    command lsblk -o NAME,TYPE,FSTYPE,LABEL,SIZE,MOUNTPOINT 2>/dev/null ||
        command lsblk
}

# List local addresses; contact a public-IP service only for explicit --public.
showIPS() {
    case $#:${1-} in 0: | 1:--public) ;; *)
        printf 'Usage: showIPS [--public]\n' >&2
        return 2
        ;;
    esac
    dotfiles_require ip || return 1
    command ip -brief address show || return 1
    if [ "${1-}" = --public ]; then
        local address
        address=$(dotfiles_public_ip) || return 1
        printf 'Public IP: %s\n' "$address"
    fi
}

# Share the explicit HTTPS lookup without requiring local networking tools.
dotfiles_public_ip() {
    dotfiles_require curl || return 1
    local address
    address=$(command curl --fail --silent --show-error --max-time 10 https://api.ipify.org) || return 1
    case $address in '' | *[!0-9a-fA-F:.]*)
        printf 'dotfiles: unexpected public IP response\n' >&2
        return 1
        ;;
    esac
    printf '%s\n' "$address"
}

# Print only the external IP; network access happens only when explicitly called.
myip() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: myip\n' >&2
        return 2
    }
    dotfiles_public_ip
}

# Clear the terminal and its scrollback only after clear succeeds.
cls() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: cls\n' >&2
        return 2
    }
    dotfiles_require clear || return 1
    command clear && printf '\033[3J'
}

# List listening TCP and UDP sockets numerically, without elevated privileges.
ports() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: ports\n' >&2
        return 2
    }
    dotfiles_require ss || return 1
    command ss -tuln
}

# Print a terminal-width rule; work without terminfo or a terminal.
printHr() {
    local width=${COLUMNS:-}
    if ! dotfiles_count "$width" 500; then
        width=80
        if [ -t 1 ] && [ -n "${TERM-}" ] && command -v tput >/dev/null 2>&1; then
            width=$(tput cols 2>/dev/null) || width=80
            dotfiles_count "$width" 500 || width=80
        fi
    fi
    printf '%*s\n' "$((10#$width))" '' | tr ' ' '='
}

# Back up one regular file to a unique sibling, even within the same second.
lbkp() {
    if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ -L "$1" ]; then
        printf 'Usage: lbkp FILE (a regular, non-symlink file)\n' >&2
        return 2
    fi
    local file=$1 backup
    case $file in /* | ./* | ../*) ;; *) file=./$file ;; esac
    backup=$(mktemp "${file}.old.$(date -u +%Y%m%dT%H%M%S).XXXXXX") || return 1
    if ! command cp -p -- "$file" "$backup"; then
        rm -f -- "$backup"
        return 1
    fi
    printf '%s\n' "$backup"
}

# Show one group name per line, defaulting to the current account.
showGroups() {
    [ "$#" -le 1 ] || {
        printf 'Usage: showGroups [USER]\n' >&2
        return 2
    }
    local groups
    groups=$(id -Gn ${1:+"$1"}) || return 1
    printf '%s\n' "$groups" | tr ' ' '\n'
}

# Generate random BYTES and encode as base64; output length is not BYTES.
genPasswd() {
    if [ "$#" -ne 1 ] || ! dotfiles_count "$1" 4096; then
        printf 'Usage: genPasswd BYTES (1..4096; base64 output)\n' >&2
        return 2
    fi
    dotfiles_require openssl || return 1
    command openssl rand -base64 "$((10#$1))"
}

# Report allocated disk usage (KiB), counting each entry once using du.
findAndSum() {
    if [ "$#" -gt 1 ] || [ ! -d "${1:-.}" ]; then
        printf 'Usage: findAndSum [DIRECTORY]\n' >&2
        return 2
    fi
    command du -sk -- "${1:-.}"
}

# Summarise one directory in human-readable units, including leading-hyphen paths.
dirsize() {
    if [ "$#" -ne 1 ] || [ ! -d "$1" ]; then
        printf 'Usage: dirsize DIRECTORY\n' >&2
        return 2
    fi
    command du -sh -- "$1"
}

# Find directories below the current directory by case-insensitive name pattern.
fd() {
    if [ "$#" -ne 1 ] || [ -z "$1" ]; then
        printf 'Usage: fd NAME_PATTERN\n' >&2
        return 2
    fi
    command find . -type d -iname "*$1*"
}

# Find regular files below the current directory by case-insensitive name pattern.
ff() {
    if [ "$#" -ne 1 ] || [ -z "$1" ]; then
        printf 'Usage: ff NAME_PATTERN\n' >&2
        return 2
    fi
    command find . -type f -iname "*$1*"
}

# Compare sorted lines without mixing errors into data; output is explicit.
# Usage: commShowSimilar FILE1 FILE2 [NEW_OUTPUT_FILE].
commShowSimilar() {
    if [ "$#" -lt 2 ] || [ "$#" -gt 3 ] || [ ! -f "$1" ] || [ ! -f "$2" ]; then
        printf 'Usage: commShowSimilar FILE1 FILE2 [NEW_OUTPUT_FILE]\n' >&2
        return 2
    fi
    local work result
    work=$(mktemp -d) || return 1
    if ! LC_ALL=C sort -- "$1" >"$work/a" ||
        ! LC_ALL=C sort -- "$2" >"$work/b" ||
        ! LC_ALL=C comm -12 "$work/a" "$work/b" >"$work/result"; then
        rm -rf -- "$work"
        return 1
    fi
    if [ "$#" -eq 3 ]; then
        if ! (
            set -C
            cat "$work/result" >"$3"
        ); then
            printf 'dotfiles: output exists or is not writable: %s\n' "$3" >&2
            rm -rf -- "$work"
            return 1
        fi
    fi
    cat "$work/result"
    result=$?
    rm -rf -- "$work"
    return "$result"
}

# URL-encode UTF-8 bytes and open a search, or print its URL on headless systems.
ddg() {
    [ "$#" -gt 0 ] || {
        printf 'Usage: ddg SEARCH WORDS...\n' >&2
        return 2
    }
    local text="$*" url='https://duckduckgo.com/?q=' char encoded i LC_ALL=C
    for ((i = 0; i < ${#text}; i++)); do
        char=${text:$i:1}
        case $char in
            [a-zA-Z0-9.~_-]) url=$url$char ;;
            *)
                printf -v encoded '%%%02X' "'$char"
                url=$url$encoded
                ;;
        esac
    done
    if [ -n "${DISPLAY-}${WAYLAND_DISPLAY-}" ] && command -v xdg-open >/dev/null 2>&1; then
        command xdg-open "$url"
    else
        printf '%s\n' "$url"
    fi
}

# Count first command words in displayed history lines, independent of timestamps.
# This is a convenience summary, not a parser for compound/multiline shell code.
topTen() {
    local lines
    lines=$(fc -ln 1 2>/dev/null) || {
        printf 'dotfiles: shell history is unavailable\n' >&2
        return 1
    }
    printf '%s\n' "$lines" | awk 'NF { n[$1]++ } END { for (c in n) print n[c], c }' |
        sort -rn | head -n 10
}

# Extract trusted archives into new per-archive directories; preserve originals.
extract() {
    local out=. archive base dest tool
    if [ "${1-}" = -C ]; then
        [ "$#" -ge 3 ] || {
            printf 'Usage: extract [-C DIRECTORY] ARCHIVE...\n' >&2
            return 2
        }
        out=$2
        shift 2
    fi
    if [ "$#" -eq 0 ] || [ ! -d "$out" ]; then
        printf 'Usage: extract [-C DIRECTORY] ARCHIVE...\n' >&2
        return 2
    fi
    for archive in "$@"; do
        [ -f "$archive" ] || {
            printf 'dotfiles: archive not found: %s\n' "$archive" >&2
            return 1
        }
        case $archive in /* | ./* | ../*) ;; *) archive=./$archive ;; esac
        base=${archive##*/}
        dest=$out/$base.extracted
        case $archive in
            *.tar | *.tar.gz | *.tgz | *.tar.bz2 | *.tbz2 | *.tar.xz | *.txz) tool=tar ;;
            *.zip) tool=unzip ;;
            *.gz) tool=gzip ;;
            *.bz2) tool=bzip2 ;;
            *.xz) tool=xz ;;
            *.rar) tool=unrar ;;
            *.7z | *.arj | *.cab | *.chm | *.deb | *.dmg | *.iso | *.lzh | *.msi | *.rpm | *.udf | *.wim | *.xar) tool=7z ;;
            *.exe) tool=cabextract ;;
            *.Z) tool='uncompress' ;;
            *)
                printf 'dotfiles: unsupported archive: %s\n' "$archive" >&2
                return 2
                ;;
        esac
        dotfiles_require "$tool" || return 1
        mkdir -- "$dest" || {
            printf 'dotfiles: extraction directory must be new: %s\n' "$dest" >&2
            return 1
        }
        case $tool in
            tar) command tar --no-same-owner --no-same-permissions -xf "$archive" -C "$dest" ;;
            unzip) command unzip -n "$archive" -d "$dest" ;;
            gzip) command gzip -dc -- "$archive" >"$dest/${base%.gz}" ;;
            bzip2) command bzip2 -dc -- "$archive" >"$dest/${base%.bz2}" ;;
            xz) command xz -dc -- "$archive" >"$dest/${base%.xz}" ;;
            uncompress) command uncompress -c "$archive" >"$dest/${base%.Z}" ;;
            unrar) command unrar x -o- "$archive" "$dest/" ;;
            7z) command 7z x -aos "-o$dest" "$archive" ;;
            cabextract) command cabextract -d "$dest" "$archive" ;;
        esac || {
            printf 'dotfiles: extraction failed; partial output retained at %s\n' "$dest" >&2
            return 1
        }
        printf 'Extracted to %s\n' "$dest"
    done
}

# Report monitor geometry only for an available X11 display.
monitorSize() {
    if [ "${XDG_SESSION_TYPE-}" = wayland ] || [ -z "${DISPLAY-}" ]; then
        printf 'dotfiles: monitorSize requires X11; use your Wayland compositor tools\n' >&2
        return 1
    fi
    dotfiles_require xrandr || return 1
    command xrandr --query
}

# Normalise cached package-update queries; no sudo or metadata refresh.
# A subshell contains cleanup traps and locale changes within this one query.
dotfiles_updates() (
    local work manager=${DOTFILES_PACKAGE_MANAGER:-auto} rc=0
    local LC_ALL=C
    export LC_ALL
    work=$(mktemp -d) || return 1
    trap 'rm -rf -- "$work"' EXIT
    if [ "$manager" = auto ]; then
        if command -v apt-get >/dev/null 2>&1; then
            manager=apt
        elif command -v dnf >/dev/null 2>&1; then
            manager=dnf
        elif command -v yum >/dev/null 2>&1; then
            manager=yum
        elif command -v zypper >/dev/null 2>&1; then
            manager=zypper
        elif command -v pacman >/dev/null 2>&1; then
            manager=pacman
        else
            printf 'dotfiles: no supported package manager found\n' >&2
            return 1
        fi
    fi
    case $manager in
        apt) command apt-get -s -o Debug::NoLocking=1 upgrade >"$work/out" 2>"$work/err" || rc=$? ;;
        dnf | yum) command "$manager" --cacheonly -q check-update >"$work/out" 2>"$work/err" || rc=$? ;;
        zypper) command zypper --xmlout --non-interactive --no-refresh list-updates >"$work/out" 2>"$work/err" || rc=$? ;;
        pacman) command pacman -Qu >"$work/out" 2>"$work/err" || rc=$? ;;
        *)
            printf 'dotfiles: unsupported package manager: %s\n' "$manager" >&2
            return 2
            ;;
    esac
    case $manager:$rc in
        apt:0 | zypper:0 | pacman:0 | dnf:0 | dnf:100 | yum:0 | yum:100) ;;
        pacman:1)
            if [ -s "$work/err" ] || [ -s "$work/out" ]; then
                cat "$work/err" >&2
                printf 'dotfiles: cached update query failed (%s)\n' "$rc" >&2
                return 1
            fi
            ;;
        *)
            cat "$work/err" >&2
            printf 'dotfiles: cached update query failed (%s)\n' "$rc" >&2
            return 1
            ;;
    esac
    cat "$work/err" >&2
    case $manager in
        apt) awk '/^Inst / { print $2 }' "$work/out" ;;
        dnf | yum) awk 'NF >= 3 && $1 ~ /[.][a-zA-Z0-9_]+$/ { print $1 }' "$work/out" ;;
        pacman) awk 'NF { print $1 }' "$work/out" ;;
        zypper)
            # Zypper's machine output contains one <update> per candidate.
            awk '/<update / {
                line=$0
                sub(/^.* name="/, "", line)
                sub(/".*$/, "", line)
                if (line != $0) print line
            }' "$work/out"
            ;;
    esac
)

# List candidate package names using local metadata; freshness is host-managed.
showUp() { dotfiles_updates; }

# Count the same normalised records, preserving query failures rather than zero.
showNUp() {
    local updates
    updates=$(dotfiles_updates) || return 1
    printf '%s\n' "$updates" | awk 'NF { n++ } END { print n+0 }'
}

# Search process arguments without parsing ps columns or matching this helper.
psg() {
    [ "$#" -eq 1 ] || {
        printf 'Usage: psg PATTERN\n' >&2
        return 2
    }
    dotfiles_require pgrep || return 1
    command pgrep -af -- "$1"
}

# Report one systemd unit and bounded warning/error logs from the last 24 hours.
svcdiag() {
    if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [ -z "$1" ] ||
        ! dotfiles_count "${2-50}" 1000; then
        printf 'Usage: svcdiag UNIT [LINES (1..1000; default 50)]\n' >&2
        return 2
    fi
    case $1 in *'*'* | *'?'* | *'['*)
        printf 'dotfiles: svcdiag requires one literal unit name, not a pattern\n' >&2
        return 2
        ;;
    esac
    dotfiles_require systemctl || return 1
    dotfiles_require journalctl || return 1
    local info
    info=$(command systemctl show --no-pager -p Id -p LoadState -p ActiveState \
        -p SubState -p Result -p ExecMainStatus -p NRestarts -- "$1") || return
    printf '%s\n' "$info"
    if printf '%s\n' "$info" | grep -q '^LoadState=not-found$'; then
        printf 'dotfiles: unit not found: %s\n' "$1" >&2
        return 1
    fi
    command journalctl --no-pager --unit="$1" --since='24 hours ago' \
        --priority=warning --lines="$((10#${2-50}))"
}

# Show listeners for a validated port; process ownership is permission-dependent.
portwho() {
    if [ "$#" -ne 1 ] || ! dotfiles_count "$1" 65535; then
        printf 'Usage: portwho PORT (1..65535)\n' >&2
        return 2
    fi
    dotfiles_require ss || return 1
    command ss -lntup "sport = :$((10#$1))"
}

# Check HTTP(S) explicitly, with verified TLS, bounded redirects and timeouts.
httpcheck() {
    if [ "$#" -ne 1 ]; then
        printf 'Usage: httpcheck http[s]://HOST/PATH\n' >&2
        return 2
    fi
    case $1 in http://?* | https://?*) ;; *)
        printf 'dotfiles: httpcheck requires an HTTP or HTTPS URL\n' >&2
        return 2
        ;;
    esac
    dotfiles_require curl || return 1
    command curl --disable --silent --show-error --fail --location --max-redirs 5 \
        --connect-timeout 5 --max-time 15 --proto '=http,https' \
        --proto-redir '=http,https' --output /dev/null \
        --write-out 'status=%{http_code}\nredirects=%{num_redirects}\nconnect_seconds=%{time_connect}\ntotal_seconds=%{time_total}\n' \
        -- "$1"
}

# Show PATH resolutions and the first version line of available trusted tools.
toolchain() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: toolchain\n' >&2
        return 2
    }
    local tool output found=0 failed=0
    local -a arguments
    for tool in cc c++ gcc g++ clang clang++ gfortran rustc cargo go javac java \
        make cmake meson ninja pkg-config ld ar; do
        command -v "$tool" >/dev/null 2>&1 || continue
        found=1
        printf '\n%s\n' "$tool"
        type -a "$tool" || return 1
        case $tool in
            go) arguments=(version) ;;
            java | javac) arguments=(-version) ;;
            *) arguments=(--version) ;;
        esac
        if output=$(GOTOOLCHAIN=local RUSTUP_AUTO_INSTALL=0 command "$tool" "${arguments[@]}" 2>&1); then
            printf '%s\n' "${output%%$'\n'*}"
        else
            printf 'dotfiles: version query failed for %s:\n%s\n' "$tool" "$output" >&2
            failed=1
        fi
    done
    [ "$found" -eq 1 ] || {
        printf 'dotfiles: no supported compiler or build tool found\n' >&2
        return 1
    }
    return "$failed"
}

# Identify build metadata in one directory without parsing or executing it.
buildinfo() {
    if [ "$#" -gt 1 ] || [ ! -d "${1-.}" ] || [ ! -r "${1-.}" ] || [ ! -x "${1-.}" ]; then
        printf 'Usage: buildinfo [READABLE_DIRECTORY]\n' >&2
        return 2
    fi
    local directory=${1-.} file kind found=0
    for file in GNUmakefile makefile Makefile CMakeLists.txt CMakePresets.json \
        meson.build build.ninja configure configure.ac SConstruct \
        MODULE.bazel WORKSPACE WORKSPACE.bazel BUILD BUILD.bazel \
        Cargo.toml go.mod pom.xml build.gradle build.gradle.kts \
        package.json pyproject.toml; do
        [ -f "$directory/$file" ] || continue
        case $file in
            GNUmakefile | makefile | Makefile) kind=Make ;;
            CMake*) kind=CMake ;;
            meson.build) kind=Meson ;;
            build.ninja) kind=Ninja ;;
            configure*) kind=Autotools ;;
            SConstruct) kind=SCons ;;
            MODULE.bazel | WORKSPACE* | BUILD*) kind=Bazel ;;
            Cargo.toml) kind=Cargo ;;
            go.mod) kind=Go ;;
            pom.xml) kind=Maven ;;
            build.gradle*) kind=Gradle ;;
            package.json) kind='Node project' ;;
            pyproject.toml) kind='Python project' ;;
        esac
        found=1
        printf '%-14s %s/%s\n' "$kind" "$directory" "$file" || return
    done
    [ "$found" -eq 1 ] || {
        printf 'dotfiles: no recognised build metadata in %s\n' "$directory" >&2
        return 1
    }
}

# Stream an explicit command to a private log, preserving its pipeline status.
# shellcheck disable=SC2154 # pipestatus is Zsh's native pipeline status array.
buildrun() (
    [ "$#" -gt 0 ] || {
        printf 'Usage: buildrun COMMAND [ARGUMENT ...]\n' >&2
        return 2
    }
    local tool state directory log stamp started=${SECONDS:-0} result log_result elapsed
    for tool in tee mktemp date stat mkdir; do dotfiles_require "$tool" || return 1; done
    if [ -n "${XDG_STATE_HOME-}" ]; then
        state=$XDG_STATE_HOME
    elif [ -n "${HOME-}" ]; then
        state=$HOME/.local/state
    else
        printf 'dotfiles: HOME or XDG_STATE_HOME is required for build logs\n' >&2
        return 2
    fi
    case $state in /*) ;; *)
        printf 'dotfiles: build logs require an absolute HOME or XDG_STATE_HOME\n' >&2
        return 2
        ;;
    esac
    umask 077
    for directory in "$state/dotfiles" "$state/dotfiles/builds"; do
        if [ -L "$directory" ]; then
            printf 'dotfiles: refusing symlinked build-log directory: %s\n' "$directory" >&2
            return 1
        fi
        mkdir -p -- "$directory" || return
        if [ ! -O "$directory" ] || [ "$(stat -c %a -- "$directory")" != 700 ]; then
            printf 'dotfiles: build-log directory must be owned by you and mode 700: %s\n' "$directory" >&2
            return 1
        fi
    done
    stamp=$(date -u +%FT%TZ) || return
    log=$(mktemp "$directory/build-$stamp.XXXXXX.log") || return
    printf '%s START command=%s\n' "$stamp" "${1//[[:cntrl:]]/?}" >>"$log" || return 1
    printf 'Build log: %s\n' "$log" >&2 || return 1
    if [ -n "${ZSH_VERSION-}" ]; then
        if "$@" 2>&1 | command tee -a -- "$log"; then
            set -- "${pipestatus[@]}"
        else
            set -- "${pipestatus[@]}"
        fi
    else
        if "$@" 2>&1 | command tee -a -- "$log"; then
            set -- "${PIPESTATUS[@]}"
        else
            set -- "${PIPESTATUS[@]}"
        fi
    fi
    result=$1 log_result=$2
    elapsed=$((${SECONDS:-0} - started))
    if [ "$log_result" -ne 0 ]; then
        printf 'dotfiles: build output logging failed: %s\n' "$log" >&2
        [ "$result" -ne 0 ] || result=1
    fi
    if ! stamp=$(date -u +%FT%TZ) ||
        ! printf '%s END exit=%s elapsed_seconds=%s\n' "$stamp" "$result" "$elapsed" >>"$log"; then
        printf 'dotfiles: cannot complete build log: %s\n' "$log" >&2
        [ "$result" -ne 0 ] || result=1
    fi
    printf 'Build exit: %s; elapsed: %ss\n' "$result" "$elapsed" >&2
    return "$result"
)

# Resolve visible v1/v2 controller directories using procfs mount roots.
dotfiles_cgroup_dirs() {
    local proc=$1
    [ -e "$proc/self/cgroup" ] || return 0
    if [ ! -r "$proc/self/cgroup" ] || [ ! -r "$proc/self/mountinfo" ]; then
        printf 'dotfiles: cannot read cgroup membership or mounts\n' >&2
        return 1
    fi
    command awk '
        function fail(message) { failed=1; print "dotfiles: " message > "/dev/stderr"; exit 1 }
        function decode(value) {
            gsub(/\\040/, " ", value)
            gsub(/\\011/, sprintf("%c", 9), value)
            gsub(/\\012/, sprintf("%c", 10), value)
            gsub(/\\134/, sprintf("%c%c", 92, 92), value)
            return value
        }
        function consider(kind, root, mountpoint, path, suffix) {
            if (!(kind in membership)) return
            path=membership[kind]
            if (path == "") fail("empty cgroup path")
            root=decode(root); mountpoint=decode(mountpoint)
            if (path ~ /[\t\n]/ || mountpoint ~ /[\t\n]/ ||
                path !~ /^\// || ("/" path "/") ~ /\/\.\.?\//)
                fail("unsupported cgroup path")
            if (path == "/" || path == root) suffix=""
            else if (root == "/") suffix=path
            else if (index(path, root "/") == 1) suffix=substr(path, length(root)+1)
            else return
            if (!(kind in selected) || length(root) < rootlength[kind]) {
                selected[kind]=mountpoint
                directory[kind]=(mountpoint == "/" ? "" : mountpoint) suffix
                if (directory[kind] == "") directory[kind]="/"
                rootlength[kind]=length(root)
            }
        }
        FILENAME == ARGV[1] {
            split($0, fields, ":")
            if (!match($0, /^[^:]*:[^:]*:/)) fail("invalid cgroup membership")
            path=substr($0, RLENGTH+1)
            if (fields[1] == "0" && fields[2] == "") membership["v2"]=path
            if (("," fields[2] ",") ~ /,cpu,/) membership["cpu"]=path
            if (("," fields[2] ",") ~ /,memory,/) membership["memory"]=path
            next
        }
        {
            if (split($0, sections, " - ") != 2) next
            split(sections[1], before, " "); split(sections[2], after, " ")
            if (after[1] == "cgroup2") consider("v2", before[4], before[5])
            if (after[1] == "cgroup") {
                if (("," after[3] ",") ~ /,cpu,/) consider("cpu", before[4], before[5])
                if (("," after[3] ",") ~ /,memory,/) consider("memory", before[4], before[5])
            }
        }
        END {
            if (failed) exit 1
            for (kind in membership) {
                if (!(kind in selected)) fail("cannot locate " kind " cgroup mount")
                printf "%s\t%s\t%s\n", kind, selected[kind], directory[kind]
            }
        }
    ' "$proc/self/cgroup" "$proc/self/mountinfo"
}

# Intersect affinity, host available memory and every visible ancestor limit.
dotfiles_build_resources() {
    local proc=$1 cpus=$2 memory groups kind mountpoint directory file quota period extra limit used
    if ! dotfiles_count "$cpus" 999999 || [ ! -r "$proc/meminfo" ]; then
        printf 'dotfiles: cannot determine CPU or memory availability\n' >&2
        return 1
    fi
    memory=$(command awk '
        /^(MemTotal|MemAvailable|MemFree):/ {
            if ($2 !~ /^[0-9]+$/ || $3 != "kB") invalid=1
        }
        /^MemTotal:/ { total=$2 }
        /^MemAvailable:/ { available=$2; found=1 }
        /^MemFree:/ { freefound=1; fallback=$2 }
        END {
            if (invalid || total <= 0 || (!found && !freefound)) exit 1
            if (!found) available=fallback
            if (available < 0 || available > total) exit 1
            printf "%.0f\n", available*1024
        }
    ' "$proc/meminfo") || {
        printf 'dotfiles: cannot parse available system memory\n' >&2
        return 1
    }
    groups=$(dotfiles_cgroup_dirs "$proc") || return
    while IFS=$'\t' read -r kind mountpoint directory; do
        [ -n "$kind" ] || continue
        while :; do
            if [ ! -d "$directory" ] || [ ! -r "$directory" ] || [ ! -x "$directory" ]; then
                printf 'dotfiles: cgroup directory is unavailable: %s\n' "$directory" >&2
                return 1
            fi
            if [ "$kind" != memory ]; then
                file=$directory/cpu.max
                [ "$kind" != cpu ] || file=$directory/cpu.cfs_quota_us
                if [ -e "$file" ]; then
                    quota=$(command cat -- "$file") || return
                    if [ "$kind" = cpu ]; then
                        period=$(command cat -- "$directory/cpu.cfs_period_us") || return
                    else
                        case $quota in *$'\n'*)
                            printf 'dotfiles: invalid CPU limit in %s\n' "$file" >&2
                            return 1
                            ;;
                        esac
                        IFS=' ' read -r quota period extra <<<"$quota"
                        [ -z "$extra" ] || {
                            printf 'dotfiles: invalid CPU limit in %s\n' "$file" >&2
                            return 1
                        }
                    fi
                    cpus=$(command awk -v cpus="$cpus" -v quota="$quota" -v period="$period" -v kind="$kind" '
                        BEGIN {
                            if (period !~ /^[0-9]+$/ || period+0 <= 0) exit 1
                            if ((kind == "v2" && quota == "max") || (kind == "cpu" && quota == "-1")) {
                                print cpus; exit
                            }
                            if (quota !~ /^[0-9]+$/ || quota+0 <= 0) exit 1
                            count=int(quota/period); if (count < 1) count=1
                            print count < cpus ? count : cpus
                        }
                    ') || {
                        printf 'dotfiles: invalid CPU limit in %s\n' "$file" >&2
                        return 1
                    }
                fi
            fi
            if [ "$kind" != cpu ]; then
                file=$directory/memory.max
                [ "$kind" != memory ] || file=$directory/memory.limit_in_bytes
                if [ -e "$file" ]; then
                    limit=$(command cat -- "$file") || return
                    if [ "$limit" != max ] || [ "$kind" = memory ]; then
                        if [ "$kind" = memory ]; then
                            used=$(command cat -- "$directory/memory.usage_in_bytes") || return
                        else
                            used=$(command cat -- "$directory/memory.current") || return
                        fi
                        memory=$(command awk -v memory="$memory" -v limit="$limit" -v used="$used" '
                            BEGIN {
                                if (limit !~ /^[0-9]+$/ || used !~ /^[0-9]+$/) exit 1
                                free=limit-used; if (free < 0) free=0
                                printf "%.0f\n", free < memory ? free : memory
                            }
                        ') || {
                            printf 'dotfiles: invalid memory limit in %s\n' "$file" >&2
                            return 1
                        }
                    fi
                fi
            fi
            [ "$directory" != "$mountpoint" ] || break
            [ "$directory" != / ] || {
                printf 'dotfiles: cgroup directory escaped its mount\n' >&2
                return 1
            }
            directory=${directory%/*}
            directory=${directory:-/}
        done
    done <<<"$groups"
    printf '%s %s\n' "$cpus" "$memory"
}

# Estimate parallel jobs with a configurable MiB budget, never below one.
buildjobs() {
    if [ "$#" -gt 1 ] || ! dotfiles_count "${1-1024}" 999999; then
        printf 'Usage: buildjobs [MIB_PER_JOB (1..999999; default 1024)]\n' >&2
        return 2
    fi
    dotfiles_require nproc || return 1
    local cpus resources memory
    cpus=$(command env -u OMP_NUM_THREADS -u OMP_THREAD_LIMIT nproc) || return
    resources=$(dotfiles_build_resources /proc "$cpus") || return
    read -r cpus memory <<<"$resources"
    command awk -v cpus="$cpus" -v memory="$memory" -v budget="$((10#${1-1024}))" '
        BEGIN {
            count=int(memory/(budget*1048576))
            if (count < 1) {
                print "dotfiles: available memory is below one job budget; recommending one job" > "/dev/stderr"
                count=1
            }
            printf "%.0f\n", count < cpus ? count : cpus
        }
    '
}

# Inspect ELF metadata without ldd, loading libraries or executing the target.
elfinfo() {
    if [ "$#" -ne 1 ] || [ ! -f "$1" ] || [ ! -r "$1" ]; then
        printf 'Usage: elfinfo READABLE_FILE\n' >&2
        return 2
    fi
    dotfiles_require file || return 1
    dotfiles_require readelf || return 1
    command file -- "$1" || return
    command readelf --wide --file-header --program-headers --dynamic -- "$1"
}

# Query installed package ownership; escape glob metacharacters for dpkg-query.
pkgowner() {
    if [ "$#" -ne 1 ] || [ -z "$1" ]; then
        printf 'Usage: pkgowner FILE\n' >&2
        return 2
    fi
    local manager=${DOTFILES_PACKAGE_MANAGER:-auto} file pattern
    dotfiles_require realpath || return 1
    file=$(command realpath --canonicalize-missing --no-symlinks -- "$1") || return
    if [ "$manager" = auto ]; then
        if command -v dpkg-query >/dev/null 2>&1; then
            manager=apt
        elif command -v rpm >/dev/null 2>&1; then
            manager=rpm
        elif command -v pacman >/dev/null 2>&1; then
            manager=pacman
        else
            printf 'dotfiles: no supported package database tool found\n' >&2
            return 1
        fi
    fi
    case $manager in
        apt)
            dotfiles_require dpkg-query || return 1
            pattern=${file//\\/\\\\}
            pattern=${pattern//\*/\\*}
            pattern=${pattern//\?/\\?}
            pattern=${pattern//\[/\\[}
            pattern=${pattern//\]/\\]}
            command dpkg-query --search -- "$pattern"
            ;;
        rpm | dnf | yum | zypper)
            dotfiles_require rpm || return 1
            command rpm -qf -- "$file"
            ;;
        pacman)
            dotfiles_require pacman || return 1
            command pacman -Qo -- "$file"
            ;;
        *)
            printf 'dotfiles: unsupported package manager: %s\n' "$manager" >&2
            return 2
            ;;
    esac
}

# Require an explicit selection when both runtimes exist; never probe via sudo.
dotfiles_container_runtime() {
    local runtime=${DOTFILES_CONTAINER_RUNTIME:-auto}
    if [ "$runtime" = auto ]; then
        if command -v docker >/dev/null 2>&1; then
            if command -v podman >/dev/null 2>&1; then
                printf 'dotfiles: both runtimes found; set DOTFILES_CONTAINER_RUNTIME=docker or podman\n' >&2
                return 2
            fi
            runtime=docker
        elif command -v podman >/dev/null 2>&1; then
            runtime=podman
        else
            printf 'dotfiles: Docker or Podman is required\n' >&2
            return 1
        fi
    fi
    case $runtime in docker | podman) ;; *)
        printf 'dotfiles: unsupported container runtime: %s\n' "$runtime" >&2
        return 2
        ;;
    esac
    dotfiles_require "$runtime" || return 1
    printf '%s\n' "$runtime"
}

# Summarise all containers; runtime status includes health when configured.
cps() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: cps\n' >&2
        return 2
    }
    local runtime
    runtime=$(dotfiles_container_runtime) || return
    command "$runtime" ps --all \
        --format $'table {{.ID}}\t{{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
}

# Capture one resource snapshot, optionally restricted to a named container.
cstats() {
    if [ "$#" -gt 1 ] || { [ "$#" -eq 1 ] && [ -z "$1" ]; }; then
        printf 'Usage: cstats [CONTAINER]\n' >&2
        return 2
    fi
    local runtime
    runtime=$(dotfiles_container_runtime) || return
    if [ "$#" -eq 1 ]; then
        command "$runtime" stats --no-stream -- "$1"
    else
        command "$runtime" stats --no-stream
    fi
}

# Print bounded timestamped logs; streaming requires an explicit --follow.
clogs() {
    local follow=0 runtime lines
    if [ "${1-}" = --follow ]; then
        follow=1
        shift
    fi
    if [ "$#" -lt 1 ] || [ "$#" -gt 2 ] || [ -z "$1" ] ||
        ! dotfiles_count "${2-200}" 10000; then
        printf 'Usage: clogs [--follow] CONTAINER [LINES (1..10000; default 200)]\n' >&2
        return 2
    fi
    lines=$((10#${2-200}))
    local -a options=(--timestamps --tail "$lines")
    [ "$follow" -eq 0 ] || options+=(--follow)
    runtime=$(dotfiles_container_runtime) || return
    command "$runtime" logs "${options[@]}" -- "$1"
}

# Inspect only selected common fields; exclude environment, arguments and labels.
cinfo() {
    if [ "$#" -ne 1 ] || [ -z "$1" ]; then
        printf 'Usage: cinfo CONTAINER\n' >&2
        return 2
    fi
    local runtime format
    runtime=$(dotfiles_container_runtime) || return
    format='name={{.Name}}
image_id={{.Image}}
state={{.State.Status}}
exit_code={{.State.ExitCode}}
restart_count={{.RestartCount}}
oom_killed={{.State.OOMKilled}}
memory_bytes={{.HostConfig.Memory}}
memory_swap_bytes={{.HostConfig.MemorySwap}}
nano_cpus={{.HostConfig.NanoCpus}}
cpu_quota={{.HostConfig.CpuQuota}}
cpu_period={{.HostConfig.CpuPeriod}}
cpuset_cpus={{.HostConfig.CpusetCpus}}
pids_limit={{if .HostConfig.PidsLimit}}{{.HostConfig.PidsLimit}}{{else}}default{{end}}'
    command "$runtime" container inspect --format "$format" -- "$1"
}

# Report runtime-managed storage without listing secrets or pruning resources.
cusage() {
    [ "$#" -eq 0 ] || {
        printf 'Usage: cusage\n' >&2
        return 2
    }
    local runtime
    runtime=$(dotfiles_container_runtime) || return
    command "$runtime" system df
}

# Print search-path entries without interpreting backslashes.
path() { printf '%s\n' "${PATH-}" | tr ':' '\n'; }
npath() { path; }
libpath() { printf '%s\n' "${LD_LIBRARY_PATH-}" | tr ':' '\n'; }

# Quote standard personal-directory names when navigating.
mus() { cd -- "$HOME/Music" || return; }
pics() { cd -- "$HOME/Pictures" || return; }
docs() { cd -- "$HOME/Documents" || return; }
dots() { cd -- "${DOTFILES_DIR:-$HOME/dotfiles}" || return; }
