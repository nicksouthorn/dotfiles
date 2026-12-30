#!/usr/bin/env bash
# =============================================================================
# SCRIPT INFORMATION
# =============================================================================
# File Name    : install.sh
# Description  : Install, inspect and restore portable user configurations
#
# Author       : Nick Southorn
# Created      : 2019-07-30
# Version      : 2.0.0
# Last Updated : 2026-12-30
#
# =============================================================================
# ENVIRONMENT & DEPENDENCIES
# =============================================================================
# Language     : Bash
# Runtime      : Bash 4.2+
# Platform     : Linux; Debian/Ubuntu, RHEL/SUSE and Arch families
# Dependencies : GNU coreutils, diffutils, findutils, util-linux flock; optional tools
#                and minimum versions are described in README.md.
# Permissions  : Run as the target user, never root. No sudo or package installs.
#
# =============================================================================
# DESCRIPTION
# =============================================================================
# Install from any repository location, using profiles and per-file backups.
# Replaced files are moved into a private, timestamped backup directory.
# A journal records each change so interrupted and complete runs can be restored.
# Restoration refuses to overwrite anything edited since installation.
# No downloads or commands from existing user configuration are executed.
#
# =============================================================================
# USAGE
# =============================================================================
# Syntax:
#   bash install.sh [install|status|doctor|restore ID|uninstall] [options]
#
# Arguments:
#   install                  Apply selected profiles (default)
#   status                   Compare selected destinations with repository files
#   doctor                   Check required and optional tools without changes
#   restore ID               Undo one installation using its journal
#   uninstall                Undo all recorded installations, newest first
#   --profile LIST           Comma-separated core,development,desktop,zsh,mail
#                            Default: core; optional roles include core
#   --target DIRECTORY       Existing home directory, owned by the current user
#   --replace                Back up and replace conflicting files
#   --dry-run                Print a plan without modifying files or logs
#   --help                   Show help
#   --version                Show version
#
# Examples:
#   bash install.sh --dry-run
#   bash install.sh --profile core,development --replace
#   bash install.sh restore 20261230T120000-000001
#
# Input        : Profile manifests and optional existing user configuration
# Output       : Installed files, private journals/backups and install.log under
#                TARGET/.local/state/dotfiles (5 MiB log rotation)
# Exit Status  : 0 success, 1 incomplete operation, 2 invalid usage,
#                3 unsupported runtime or platform
#
# =============================================================================
# CHANGE HISTORY
# =============================================================================
# Version  Date        Author          Description
# -------  ----------  --------------  ---------------------------------------
# 2.0.0    2026-12-30  Nick Southorn   Add profiles, backups, restore and logging
# 1.2      2019-07-30  Nick Southorn   Legacy symlink installer
#
# =============================================================================

if [ -z "${BASH_VERSION-}" ]; then
    echo 'dotfiles: run this script with Bash' >&2
    exit 3
fi
if [ "${BASH_VERSINFO[0]}" -lt 4 ] ||
    { [ "${BASH_VERSINFO[0]}" -eq 4 ] && [ "${BASH_VERSINFO[1]}" -lt 2 ]; }; then
    echo 'dotfiles: Bash 4.2 or newer is required' >&2
    exit 3
fi
set -uo pipefail
export LC_ALL=C
VERSION=2.0.0
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || exit 1
TARGET=${HOME-}
STATE=''
STATE_REL=.local/state/dotfiles
CONFIG_REL=.config
DRY=0
REPLACE=0
RUN=''
COMMAND=install
RESTORE_ID=''
PROFILES=core
declare -a ENTRIES=()
REQUIRED_TOOLS=(cat chmod cmp cp cut date dirname find flock ln mkdir mv
    readlink rm sed sha256sum sort stat tac touch uname wc)

# Print a diagnostic without allowing control characters to affect the terminal.
error() { printf 'dotfiles: %s\n' "${*//[[:cntrl:]]/?}" >&2; }

# Display supported operations; no other script modules are needed.
usage() {
    sed -n '/^# Syntax:/,/^# Input /p' "$REPO/install.sh" |
        sed '$d; s/^# \{0,1\}//'
}

# Keep audit entries on one line; private logging is mandatory for mutations.
log() {
    [ "$DRY" -eq 0 ] || return 0
    local message=${*//[[:cntrl:]]/?}
    printf '%s pid=%s uid=%s %s\n' "$(date -u +%FT%TZ)" "$$" "$EUID" "$message" \
        >>"$STATE/install.log" || {
        error 'audit log write failed'
        return 1
    }
}

# Accept a relative manifest path without traversal, tabs or newlines.
relative_path() {
    [[ -n $1 && $1 != /* && $1 != *$'\t'* && $1 != *$'\n'* &&
        /$1/ != *'/../'* && /$1/ != *'/./'* && $1 != *'//'* ]]
}

# Require private state paths and refuse symlinks before opening mutable files.
private_dir() {
    local path=$1
    if [ ! -e "$path" ] && [ ! -L "$path" ]; then
        mkdir -m 700 -- "$path" || return 1
    fi
    if [ ! -d "$path" ] || [ -L "$path" ] || [ "$(stat -c %u "$path")" != "$EUID" ] ||
        [ "$(stat -c %a "$path")" != 700 ]; then
        error "unsafe state directory: $path"
        return 1
    fi
}

# Refuse symlinked destination parents, so installation cannot escape TARGET.
# In mutation mode, create missing parents as the current user.
parents() {
    local rel=$1 create=${2:-0} part path=$TARGET
    local -a parts
    IFS='/' read -r -a parts <<<"$rel"
    local i
    for ((i = 0; i < ${#parts[@]} - 1; i++)); do
        part=${parts[i]}
        path=$path/$part
        [ ! -L "$path" ] || {
            error "symlinked parent: $path"
            return 1
        }
        if [ -e "$path" ]; then
            if [ ! -d "$path" ] || [ ! -O "$path" ] || [ ! -w "$path" ]; then
                error "unusable parent: $path"
                return 1
            fi
        elif [ "$create" -eq 1 ]; then
            mkdir -m 700 -- "$path" || return 1
        fi
    done
}

# Create private logs/history under the selected home and serialise all changes.
init_state() {
    parents "$STATE_REL/lock" 1 || return 1
    private_dir "$STATE" || return 1
    private_dir "$STATE/runs" || return 1
    local file
    for file in lock install.log; do
        if [ -e "$STATE/$file" ] || [ -L "$STATE/$file" ]; then
            if [ ! -f "$STATE/$file" ] || [ -L "$STATE/$file" ] ||
                [ ! -O "$STATE/$file" ] || [ "$(stat -c %a "$STATE/$file")" != 600 ]; then
                error "unsafe state file: $file"
                return 1
            fi
        fi
    done
    exec 9>"$STATE/lock"
    flock -w 5 9 || {
        error 'another installer is running'
        return 1
    }
    if [ -f "$STATE/install.log" ] && [ "$(stat -c %s "$STATE/install.log")" -gt 5242880 ]; then
        mv -T -- "$STATE/install.log" "$STATE/install.log.1" || return 1
    fi
    touch "$STATE/install.log" && chmod 600 "$STATE/install.log"
}

# Expand selected profiles into deduplicated destination/mode/source entries.
load_profiles() {
    local profile mode source destination extra
    local -a selected
    local -A seen=()
    [[ $PROFILES != ,* && $PROFILES != *, && $PROFILES != *,,* ]] || {
        error 'profile list contains an empty name'
        return 2
    }
    IFS=',' read -r -a selected <<<"core,$PROFILES"
    for profile in "${selected[@]}"; do
        case $profile in core | development | desktop | zsh | mail) ;;
        *)
            error "unknown profile: $profile"
            return 2
            ;;
        esac
        while IFS=$'\t' read -r mode source destination extra; do
            [[ -n $mode && $mode != '#'* ]] || continue
            if ! [[ $mode = link || $mode = copy || $mode = exec ]] ||
                [ -n "$extra" ] || ! relative_path "$source" || ! relative_path "$destination"; then
                error "invalid manifest entry: $profile"
                return 2
            fi
            if [[ $destination = .config/* ]]; then
                destination=$CONFIG_REL/${destination#.config/}
            fi
            [ -f "$REPO/$source" ] || {
                error "missing source: $source"
                return 1
            }
            [ -z "${seen[$destination]-}" ] || continue
            seen[$destination]=1
            ENTRIES+=("$mode"$'\t'"$source"$'\t'"$destination")
        done <"$REPO/profiles/$profile.tsv"
    done
}

# Test whether a destination already matches its desired link or seed copy.
matches() {
    local mode=$1 source=$2 dest=$3
    if [ "$mode" = link ]; then
        [ -L "$dest" ] && [ "$(readlink -- "$dest")" = "$REPO/$source" ]
    else
        [ -f "$dest" ] && [ ! -L "$dest" ] && cmp -s -- "$REPO/$source" "$dest" &&
            { [ "$mode" != exec ] || [ -x "$dest" ]; }
    fi
}

# Identify an installed object for safe restoration without following symlinks.
fingerprint() {
    local mode digest
    if [ -L "$1" ]; then
        digest=$(readlink -- "$1") || return 1
        printf 'link:%s\n' "$digest"
    elif [ -f "$1" ]; then
        mode=$(stat -c %a -- "$1") || return 1
        digest=$(sha256sum -- "$1" | cut -d ' ' -f 1) || return 1
        printf 'file:%s:%s\n' "$mode" "$digest"
    else
        return 1
    fi
}

# Create the per-run journal only when the first actual file change is needed.
begin_run() {
    [ -z "$RUN" ] || return 0
    local stamp sequence=1
    stamp=$(date -u +%Y%m%dT%H%M%S)
    printf -v RUN '%s/runs/%s-%06d' "$STATE" "$stamp" "$sequence"
    while [ -e "$RUN" ]; do
        sequence=$((sequence + 1))
        printf -v RUN '%s/runs/%s-%06d' "$STATE" "$stamp" "$sequence"
    done
    mkdir -m 700 "$RUN" || return 1
    mkdir -m 700 "$RUN/backup" "$RUN/new" || return 1
    : >"$RUN/manifest.tsv" || return 1
    log "BEGIN id=${RUN##*/} profiles=$PROFILES target=$TARGET"
}

# Install a single object, journalling before mutation for crash recovery.
install_entry() {
    local mode=$1 source=$2 rel=$3 index expected had=0 dest=$TARGET/$3
    parents "$rel" "$((1 - DRY))" || return 1
    if matches "$mode" "$source" "$dest"; then
        printf 'UNCHANGED %s\n' "$rel"
        return 0
    fi
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        # Seed copies belong to the user after installation; never refresh them.
        if [ "$mode" = copy ] && [ "$REPLACE" -eq 0 ]; then
            printf 'KEEP local configuration %s\n' "$rel"
            return 0
        fi
        [ "$REPLACE" -eq 1 ] || {
            error "conflict: $rel (use --replace to back up)"
            return 1
        }
        had=1
    fi
    printf '%s %s -> %s\n' "$([ "$DRY" -eq 1 ] && echo PLAN || echo INSTALL)" "$source" "$rel"
    [ "$DRY" -eq 0 ] || return 0
    begin_run || return 1
    index=$(wc -l <"$RUN/manifest.tsv")
    if [ "$mode" = link ]; then
        ln -s -- "$REPO/$source" "$RUN/new/$index" || return 1
    else
        cp -- "$REPO/$source" "$RUN/new/$index" || return 1
        if [ "$mode" = exec ]; then
            chmod 755 "$RUN/new/$index" || return 1
        else
            chmod 600 "$RUN/new/$index" || return 1
        fi
    fi
    expected=$(fingerprint "$RUN/new/$index") || return 1
    printf '%s\t%s\t%s\t%s\n' "$index" "$rel" "$had" "$expected" >>"$RUN/manifest.tsv" || return 1
    log "INSTALL path=$rel backup=$had" || return 1
    if [ "$had" -eq 1 ]; then
        mv -T -- "$dest" "$RUN/backup/$index" || return 1
    fi
    mv -T -- "$RUN/new/$index" "$dest"
}

# Undo one run in reverse order; refuse to overwrite post-install user edits.
restore_run() {
    local id=$1 run index rel had expected dest current failed=0
    [[ $id =~ ^[0-9]{8}T[0-9]{6}-[a-zA-Z0-9]{6}$ ]] ||
        {
            error 'invalid run ID'
            return 2
        }
    run=$STATE/runs/$id
    if [ ! -d "$run" ] || [ -L "$run" ] || [ ! -f "$run/manifest.tsv" ] ||
        [ -L "$run/manifest.tsv" ]; then
        error "run not found: $id"
        return 1
    fi
    if [ -f "$run/restored" ]; then
        printf 'ALREADY RESTORED %s\n' "$id"
        return 0
    fi
    while IFS=$'\t' read -r index rel had expected; do
        if ! [[ $index =~ ^[0-9]+$ && $had =~ ^[01]$ ]] || ! relative_path "$rel"; then
            error 'invalid restore manifest'
            return 1
        fi
        [ ! -f "$run/done-$index" ] || continue
        dest=$TARGET/$rel
        parents "$rel" 0 || {
            failed=1
            continue
        }
        # A completed backup move can precede its completion marker on a crash.
        # Never touch the restored object again, even if the user has edited it.
        if [ "$had" -eq 1 ] && [ -f "$run/restoring-$index" ] &&
            [ ! -e "$run/backup/$index" ] && [ ! -L "$run/backup/$index" ] &&
            { [ -e "$dest" ] || [ -L "$dest" ]; }; then
            if [ "$DRY" -eq 0 ]; then
                log "RESTORE recovered id=$id path=$rel" || return 1
                touch "$run/done-$index" || return 1
            fi
            continue
        fi
        # A staged object still in new/ means the install never reached dest.
        if [ -e "$run/new/$index" ] || [ -L "$run/new/$index" ]; then
            if [ ! -e "$run/backup/$index" ] && [ ! -L "$run/backup/$index" ]; then
                if [ "$DRY" -eq 0 ]; then
                    touch "$run/done-$index" || return 1
                fi
                continue
            fi
            current=''
            if [ -e "$dest" ] || [ -L "$dest" ]; then
                error "restore conflict: $rel"
                failed=1
                continue
            fi
        else
            if [ -e "$dest" ] || [ -L "$dest" ]; then
                current=$(fingerprint "$dest") || {
                    error "unsupported or unreadable restore object: $rel"
                    failed=1
                    continue
                }
                if [ "$current" != "$expected" ]; then
                    error "modified since install: $rel"
                    failed=1
                    continue
                fi
            fi
        fi
        if [ "$had" -eq 1 ] && [ ! -e "$run/backup/$index" ] && [ ! -L "$run/backup/$index" ]; then
            error "backup missing: $rel"
            failed=1
            continue
        fi
        printf 'RESTORE %s\n' "$rel"
        [ "$DRY" -eq 0 ] || continue
        log "RESTORE id=$id path=$rel" || return 1
        touch "$run/restoring-$index" || return 1
        [ ! -e "$dest" ] && [ ! -L "$dest" ] || rm -- "$dest" || return 1
        if [ "$had" -eq 1 ]; then
            mv -T -- "$run/backup/$index" "$dest" || return 1
        fi
        touch "$run/done-$index" || return 1
    done < <(tac "$run/manifest.tsv")
    if [ "$failed" -eq 0 ] && [ "$DRY" -eq 0 ]; then
        touch "$run/restored" || return 1
        log "RESTORED id=$id" || return 1
    fi
    return "$failed"
}

# Print tool availability without installing packages or accessing the network.
doctor() {
    local tool failed=0
    printf 'Required: Bash 4.2+, Linux, GNU coreutils/diffutils/findutils, util-linux\n'
    for tool in "${REQUIRED_TOOLS[@]}"; do
        if command -v "$tool" >/dev/null 2>&1; then
            printf 'OK       %s\n' "$tool"
        else
            printf 'MISSING  %s\n' "$tool"
            failed=1
        fi
    done
    printf '\nOptional (functions and profiles degrade gracefully):\n'
    for tool in git vim zsh bash-completion shellcheck shfmt bc openssl rsync \
        curl xdg-open xrandr htop picom conky fastfetch; do
        if [ "$tool" = bash-completion ]; then
            [ -r /usr/share/bash-completion/bash_completion ] ||
                [ -r /etc/bash_completion ] || {
                printf 'OPTIONAL %s\n' "$tool"
                continue
            }
        elif ! command -v "$tool" >/dev/null 2>&1; then
            printf 'OPTIONAL %s\n' "$tool"
            continue
        fi
        printf 'OK       %s\n' "$tool"
    done
    return "$failed"
}

# Parse explicit options, validate the target and dispatch with one operation lock.
main() {
    local arg entry mode source dest id failed=0
    if [ "$#" -gt 0 ] && [[ $1 != -* ]]; then
        COMMAND=$1
        shift
    fi
    case $COMMAND in
        install | status | doctor | uninstall) ;;
        restore)
            [ "$#" -gt 0 ] || {
                error 'restore needs a run ID'
                return 2
            }
            RESTORE_ID=$1
            shift
            ;;
        *)
            error "unknown command: $COMMAND"
            return 2
            ;;
    esac
    while [ "$#" -gt 0 ]; do
        arg=$1
        case $arg in
            --profile | --target)
                if [ "$#" -lt 2 ] || [ -z "$2" ]; then
                    error "$arg needs a value"
                    return 2
                fi
                case $arg in --profile) PROFILES=$2 ;; --target) TARGET=$2 ;; esac
                shift
                ;;
            --replace) REPLACE=1 ;;
            --dry-run) DRY=1 ;;
            --help | -h)
                usage
                return
                ;;
            --version)
                printf '%s\n' "$VERSION"
                return
                ;;
            *)
                error "unknown option: $arg"
                return 2
                ;;
        esac
        shift
    done
    [ "$(uname -s)" = Linux ] || {
        error 'Linux is required'
        return 3
    }
    [ "$COMMAND" != doctor ] || {
        doctor
        return $?
    }
    for arg in "${REQUIRED_TOOLS[@]}"; do
        command -v "$arg" >/dev/null 2>&1 || {
            error "required command not found: $arg"
            return 3
        }
    done
    [ "$EUID" -ne 0 ] || {
        error 'run as the target user, not root'
        return 1
    }
    if [[ $TARGET = *$'\t'* || $TARGET = *$'\n'* ]] ||
        [ ! -d "$TARGET" ] || [ ! -O "$TARGET" ]; then
        error 'target must be an existing directory owned by you'
        return 2
    fi
    TARGET=$(cd -- "$TARGET" && pwd -P) || return 1
    [ "$TARGET" != / ] || {
        error 'refusing filesystem root'
        return 2
    }
    local config=${XDG_CONFIG_HOME:-"$TARGET/.config"}
    local state=${XDG_STATE_HOME:-"$TARGET/.local/state"}
    case $config in "$TARGET"/*) CONFIG_REL=${config#"$TARGET"/} ;;
    *)
        error 'XDG_CONFIG_HOME must be inside the target home'
        return 2
        ;;
    esac
    case $state in "$TARGET"/*) STATE_REL=${state#"$TARGET"/}/dotfiles ;;
    *)
        error 'XDG_STATE_HOME must be inside the target home'
        return 2
        ;;
    esac
    if ! relative_path "$CONFIG_REL" || ! relative_path "$STATE_REL"; then
        error 'invalid XDG directory path'
        return 2
    fi
    STATE=$TARGET/$STATE_REL
    load_profiles || return $?
    if [ "$COMMAND" = status ]; then
        for entry in "${ENTRIES[@]}"; do
            IFS=$'\t' read -r mode source dest <<<"$entry"
            if matches "$mode" "$source" "$TARGET/$dest"; then
                printf 'MATCH %s\n' "$dest"
            else
                printf 'UNMANAGED/DIFFERENT %s\n' "$dest"
            fi
        done
        return 0
    fi
    umask 077
    if [ "$DRY" -eq 0 ]; then
        init_state || return 1
        log "START command=$COMMAND profiles=$PROFILES" || return 1
        trap 'error "interrupted; use restore with the recorded run ID"; exit 130' INT TERM
    fi
    case $COMMAND in
        install)
            for entry in "${ENTRIES[@]}"; do
                IFS=$'\t' read -r mode source dest <<<"$entry"
                install_entry "$mode" "$source" "$dest" || failed=1
            done
            [ -z "$RUN" ] || printf 'Restore ID: %s\n' "${RUN##*/}"
            ;;
        restore) restore_run "$RESTORE_ID" || failed=1 ;;
        uninstall)
            if [ -d "$STATE/runs" ]; then
                while IFS= read -r id; do
                    restore_run "$id" || {
                        failed=1
                        break
                    }
                done < <(find "$STATE/runs" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort -r)
            fi
            ;;
    esac
    [ "$DRY" -eq 1 ] || log "END status=$failed" || return 1
    return "$failed"
}

main "$@"
