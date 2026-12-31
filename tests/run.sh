#!/usr/bin/env bash
# =============================================================================
# SCRIPT INFORMATION
# =============================================================================
# File Name    : run.sh
# Description  : Run isolated dotfiles regression tests with a private audit log
#
# Author       : Nick Southorn
# Created      : 2026-12-30
# Version      : 1.3.0
# Last Updated : 2026-12-31
#
# =============================================================================
# ENVIRONMENT & DEPENDENCIES
# =============================================================================
# Language     : Bash
# Runtime      : Bash 4.2+
# Platform     : Linux
# Dependencies : Installer dependencies; optional Vim and Zsh tests run if present
# Permissions  : Unprivileged user; tests never touch the user's real dotfiles
#
# =============================================================================
# DESCRIPTION
# =============================================================================
# Run each case in a fresh temporary HOME. Record names, UTC timestamps, results
# and captured output in a mode-600 log. Dependency mocks prevent package updates,
# external network requests and desktop launches. Temporary fixtures are removed
# at exit. See README.md for distro and optional application coverage.
#
# =============================================================================
# USAGE
# =============================================================================
# Syntax:
#   bash tests/run.sh [--log FILE]
# Arguments:
#   --log FILE    New log file; default: XDG_STATE_HOME/dotfiles/tests/RUN.log
#   --help        Show help
# Examples:
#   bash tests/run.sh
#   bash tests/run.sh --log /tmp/dotfiles-tests.log
# Input        : Repository source and test fixtures
# Output       : Test summary and a private persistent log
# Exit Status  : 0 all cases pass, 1 failures, 2 invalid usage
#
# =============================================================================
# CHANGE HISTORY
# =============================================================================
# Version  Date        Author          Description
# -------  ----------  --------------  ---------------------------------------
# 1.3.0    2026-12-31  Nick Southorn   Test two-line Bash and Zsh prompts
# 1.2.0    2026-12-30  Nick Southorn   Test logged builds, cgroup limits and storage reports
# 1.1.0    2026-12-30  Nick Southorn   Test application, compiler and container diagnostics
# 1.0.0    2026-12-30  Nick Southorn   Initial release
#
# =============================================================================
# Each callback intentionally uses the fixture variables inside its case subshell.
# shellcheck disable=SC2030,SC2031
set -uo pipefail
REPO=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P) || exit 1
ZSH_BIN=$(command -v zsh) || ZSH_BIN=''
LOG=${XDG_STATE_HOME:-"$HOME/.local/state"}/dotfiles/tests/$(date -u +%Y%m%dT%H%M%S)-$$.log
case ${1-} in
    --help)
        printf 'Usage: bash tests/run.sh [--log NEW_FILE]\n'
        exit 0
        ;;
    --log)
        [ "$#" -eq 2 ] || {
            printf 'Usage: bash tests/run.sh [--log NEW_FILE]\n' >&2
            exit 2
        }
        LOG=$2
        ;;
    '') ;;
    *)
        printf 'Usage: bash tests/run.sh [--log NEW_FILE]\n' >&2
        exit 2
        ;;
esac
[ "$EUID" -ne 0 ] || {
    printf 'Run regression tests as a non-root user.\n' >&2
    exit 1
}
umask 077
mkdir -p -- "$(dirname -- "$LOG")" || exit 1
(
    set -C
    : >"$LOG"
) || {
    printf 'Cannot create new test log: %s\n' "$LOG" >&2
    exit 1
}
WORK=$(mktemp -d) || exit 1
trap 'rm -rf -- "$WORK"' EXIT
PASSED=0
FAILED=0
SKIPPED=0

# Fail explicitly, rather than relying on commands that merely print diagnostics.
assert() { "$@" || {
    printf 'ASSERTION FAILED: %s\n' "$*" >&2
    return 1
}; }
reject() { if "$@"; then
    printf 'UNEXPECTED SUCCESS: %s\n' "$*" >&2
    return 1
fi; }
contains() { grep -qF -- "$2" "$1"; }

# Run a case outside an if-condition so errexit applies within the test subshell.
test_case() {
    local name=$1 rc
    shift
    printf '%s BEGIN %s\n' "$(date -u +%FT%TZ)" "$name" >>"$LOG" || exit 1
    (
        set -e
        CASE_DIR=$(mktemp -d "$WORK/case.XXXXXX")
        export HOME=$CASE_DIR/home
        mkdir -p "$HOME" "$CASE_DIR/stub"
        unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME XDG_STATE_HOME
        unset DOTFILES_CONTAINER_RUNTIME DOTFILES_PACKAGE_MANAGER DOTFILES_MONITOR_CONFIG
        export PATH=/usr/local/bin:/usr/bin:/bin
        export NO_COLOR=1 TERM=dumb
        unset DISPLAY WAYLAND_DISPLAY
        "$@"
    ) >"$WORK/output" 2>&1
    rc=$?
    cat "$WORK/output" >>"$LOG" || exit 1
    printf '%s END status=%s %s\n' "$(date -u +%FT%TZ)" "$rc" "$name" >>"$LOG" || exit 1
    if [ "$rc" -eq 0 ]; then
        PASSED=$((PASSED + 1))
        printf 'PASS %s\n' "$name"
    else
        FAILED=$((FAILED + 1))
        printf 'FAIL %s (see log)\n' "$name"
        cat "$WORK/output"
    fi
}

# Add an executable fixture tool; bodies are test-owned, not user input.
stub() {
    printf '#!/usr/bin/env bash\n%s\n' "$2" >"$CASE_DIR/stub/$1"
    chmod +x "$CASE_DIR/stub/$1"
    export PATH=$CASE_DIR/stub:/usr/bin:/bin
}

install_core() { bash "$REPO/install.sh" --target "$HOME" "$@"; }
run_id() { find "$HOME/.local/state/dotfiles/runs" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort | tail -n 1; }

dry_run() {
    install_core --dry-run >"$CASE_DIR/out"
    assert contains "$CASE_DIR/out" PLAN
    assert test -z "$(find "$HOME" -mindepth 1 -print -quit)"
}
clean_install() {
    install_core
    assert test -L "$HOME/.bashrc"
    assert test -f "$HOME/.config/dotfiles/functions.sh"
    assert test -x "$HOME/.local/bin/diskSpace"
    "$HOME/.local/bin/diskSpace" "$HOME"
    assert test -f "$HOME/.local/state/dotfiles/install.log"
    assert test "$(stat -c %a "$HOME/.local/state/dotfiles/install.log")" = 600
    assert test "$(stat -c %a "$HOME/.local/state/dotfiles")" = 700
}
idempotent_install() {
    install_core
    local before after
    before=$(find "$HOME/.local/state/dotfiles/runs" -mindepth 1 -maxdepth 1 -type d | wc -l)
    install_core >"$CASE_DIR/out"
    after=$(find "$HOME/.local/state/dotfiles/runs" -mindepth 1 -maxdepth 1 -type d | wc -l)
    assert test "$before" = "$after"
    assert contains "$CASE_DIR/out" UNCHANGED
}
conflicts_backup_restore() {
    printf 'original bashrc\n' >"$HOME/.bashrc"
    reject install_core
    assert contains "$HOME/.bashrc" 'original bashrc'
    install_core --replace
    local id
    id=$(run_id)
    assert test -L "$HOME/.bashrc"
    bash "$REPO/install.sh" restore "$id" --target "$HOME"
    assert test ! -L "$HOME/.bashrc"
    assert contains "$HOME/.bashrc" 'original bashrc'
}
uninstall_clean() {
    install_core
    bash "$REPO/install.sh" uninstall --target "$HOME"
    assert test ! -e "$HOME/.bashrc"
    assert test ! -L "$HOME/.bashrc"
    bash "$REPO/install.sh" uninstall --target "$HOME"
}
preserve_local_edits() {
    install_core
    rm "$HOME/.bashrc"
    printf 'new local work\n' >"$HOME/.bashrc"
    reject bash "$REPO/install.sh" uninstall --target "$HOME"
    assert contains "$HOME/.bashrc" 'new local work'
}
directory_backup() {
    mkdir "$HOME/.bashrc"
    printf 'important\n' >"$HOME/.bashrc/keep"
    install_core --replace
    bash "$REPO/install.sh" uninstall --target "$HOME"
    assert contains "$HOME/.bashrc/keep" important
}
broken_symlink() {
    ln -s "$CASE_DIR/nonexistent" "$HOME/.bashrc"
    install_core --replace
    bash "$REPO/install.sh" uninstall --target "$HOME"
    assert test "$(readlink "$HOME/.bashrc")" = "$CASE_DIR/nonexistent"
}
reject_parent_symlink() {
    mkdir "$CASE_DIR/outside"
    ln -s "$CASE_DIR/outside" "$HOME/.config"
    reject install_core
    assert test -z "$(find "$CASE_DIR/outside" -mindepth 1 -print -quit)"
}
explicit_target() {
    local other=$CASE_DIR/other
    mkdir "$other"
    bash "$REPO/install.sh" --target "$other"
    assert test -L "$other/.bashrc"
    assert test ! -e "$HOME/.bashrc"
}
source_with_spaces() {
    local clone=$CASE_DIR/repo\ with\ spaces
    mkdir "$clone"
    cp -R "$REPO/." "$clone"
    # Do not rely on the caller's current working directory.
    (
        cd /
        bash "$clone/install.sh" --target "$HOME"
    )
    assert test "$(readlink "$HOME/.bashrc")" = "$clone/.bashrc"
}
target_with_spaces() {
    mkdir "$CASE_DIR/home with spaces"
    bash "$REPO/install.sh" --target "$CASE_DIR/home with spaces"
    bash "$REPO/install.sh" uninstall --target "$CASE_DIR/home with spaces"
    assert test ! -L "$CASE_DIR/home with spaces/.bashrc"
}
seed_preservation() {
    install_core --profile desktop
    local seed=$HOME/.config/htop/htoprc
    assert test ! -L "$seed"
    printf '\n# custom layout\n' >>"$seed"
    install_core --profile desktop
    assert contains "$seed" '# custom layout'
    reject bash "$REPO/install.sh" uninstall --target "$HOME"
    assert contains "$seed" '# custom layout'
}
all_profiles() {
    install_core --profile core,development,desktop,zsh,mail
    assert test -L "$HOME/.vimrc"
    assert test -L "$HOME/.zshrc"
    assert test -f "$HOME/.config/mutt/muttrc.example"
    assert test ! -e "$HOME/.muttrc"
    assert test ! -e "$HOME/.viminfo"
    assert test ! -e "$HOME/.config/htop/htoprc.save"
}
argument_validation() {
    reject install_core --profile unknown
    reject install_core --profile core,
    reject install_core --profile core,,desktop
    reject install_core --target "$CASE_DIR/missing"
    reject bash "$REPO/install.sh" restore ../../etc
    reject install_core --target
    reject bash "$REPO/install.sh" surprise
}
no_network() {
    stub curl 'echo "UNEXPECTED network" >&2; exit 99'
    stub wget 'echo "UNEXPECTED network" >&2; exit 99'
    install_core --profile development
}
log_failure() {
    mkdir -p "$HOME/.local/state/dotfiles"
    chmod 700 "$HOME/.local/state/dotfiles"
    ln -s "$CASE_DIR/victim" "$HOME/.local/state/dotfiles/install.log"
    reject install_core
    assert test ! -e "$CASE_DIR/victim"
    assert test ! -e "$HOME/.bashrc"
}
noninteractive_startup() {
    local before=$PATH
    . "$REPO/.bashrc"
    assert test "$PATH" = "$before"
    assert test -z "$(alias)"
}
interactive_startup() {
    install_core
    bash --noprofile --rcfile "$HOME/.bashrc" -ic \
        '[[ $PS1 != *$'"'"'\e'"'"'* ]]; ! alias cp; type extract; source "$HOME/.bashrc"; printf "PATH=%s\n" "$PATH"' \
        >"$CASE_DIR/out" 2>"$CASE_DIR/err"
    reject contains "$CASE_DIR/err" 'No such file'
    assert contains "$CASE_DIR/out" 'extract is a function'
}

# Create diverged local repositories without using network access.
prompt_repository() {
    git init -q --bare "$CASE_DIR/origin"
    git init -q "$HOME/project"
    git -C "$HOME/project" symbolic-ref HEAD refs/heads/main
    git -C "$HOME/project" config user.name Tester
    git -C "$HOME/project" config user.email test@example.invalid
    printf 'initial\n' >"$HOME/project/tracked"
    git -C "$HOME/project" add tracked
    git -C "$HOME/project" commit -qm initial
    git -C "$HOME/project" remote add origin "$CASE_DIR/origin"
    git -C "$HOME/project" push -qu origin main
    git --git-dir="$CASE_DIR/origin" symbolic-ref HEAD refs/heads/main
    git clone -q "$CASE_DIR/origin" "$CASE_DIR/other"
    git -C "$CASE_DIR/other" config user.name Tester
    git -C "$CASE_DIR/other" config user.email test@example.invalid
    printf 'remote\n' >"$CASE_DIR/other/remote"
    git -C "$CASE_DIR/other" add remote
    git -C "$CASE_DIR/other" commit -qm remote
    git -C "$CASE_DIR/other" push -q
    git -C "$HOME/project" fetch -q origin
    printf 'local\n' >"$HOME/project/local"
    git -C "$HOME/project" add local
    git -C "$HOME/project" commit -qm local
    printf 'changed\n' >>"$HOME/project/tracked"
    printf 'untracked\n' >"$HOME/project/new-file"
    export VIRTUAL_ENV="$HOME/virtual environments/app-env"
}

# Verify Bash prompt content, previous status and existing prompt hooks.
bash_prompt() {
    install_core
    prompt_repository
    cd "$HOME/project"
    bash --noprofile --norc -ic '
        PROMPT_COMMAND='\''printf "hook\n" >>"$HOME/hooks"'\''
        source "$HOME/.bashrc"
        false
        eval "$PROMPT_COMMAND"
        [[ $_DOTFILES_LAST_STATUS = 1 ]]
        [[ $(cat "$HOME/hooks") = hook ]]
        rendered=$(dotfiles_prompt_info "$_DOTFILES_LAST_STATUS")
        printf "%s\n" "$rendered" >"$HOME/rendered"
        [[ $PS1 = *"\\n> "* ]]
        [[ $PS1 != *"\\e"* ]]
        [[ $rendered = *"exit:1"* ]]
        [[ $rendered = *"venv:app-env"* ]]
        [[ $rendered = *"git:main"* ]]
        [[ $rendered = *" *"* && $rendered = *" ?"* ]]
        [[ $rendered = *"ahead:1"* && $rendered = *"behind:1"* ]]
        [[ $VIRTUAL_ENV_DISABLE_PROMPT = 1 ]]
        source "$HOME/.bashrc"
        [[ $PROMPT_COMMAND != *"_dotfiles_capture_status;_dotfiles_capture_status"* ]]
        true
        eval "$PROMPT_COMMAND"
        [[ $(dotfiles_prompt_info "$_DOTFILES_LAST_STATUS") != *"exit:"* ]]
    ' >"$CASE_DIR/out" 2>"$CASE_DIR/err"
    reject contains "$CASE_DIR/err" 'command not found'
}

# Check clean and detached states, safe path rendering, and narrow-screen truncation.
# Fixture names and stub bodies deliberately contain literal shell expansions.
# shellcheck disable=SC2016
prompt_details() {
    install_core
    prompt_repository
    . "$REPO/shell/functions.sh"
    cd "$HOME/project"
    git reset -q --hard HEAD
    rm "$HOME/project/new-file"
    local info
    info=$(COLUMNS=200 dotfiles_prompt_info 0)
    [[ $info = *'git:main'* && $info != *' *'* && $info != *' ?'* && $info != *'exit:'* ]] ||
        {
            printf 'Unexpected clean prompt: %s\n' "$info"
            return 1
        }
    git checkout -q --detach
    info=$(COLUMNS=200 dotfiles_prompt_info 42)
    [[ $info = *'git:detached:'* && $info = *'exit:42'* ]] ||
        {
            printf 'Unexpected detached prompt: %s\n' "$info"
            return 1
        }
    unset VIRTUAL_ENV
    cd "$HOME"
    info=$(COLUMNS=200 dotfiles_prompt_info 0)
    [[ $info = *' ~'* && $info != *'git:'* && $info != *'venv:'* ]] ||
        {
            printf 'Unexpected non-repository prompt: %s\n' "$info"
            return 1
        }
    mkdir -p "$HOME/a-very-long-directory-name/and-another-long-directory"
    cd "$HOME/a-very-long-directory-name/and-another-long-directory"
    info=$(COLUMNS=40 dotfiles_prompt_info 0)
    [[ $info = *'...'* ]]
    [ "${#info}" -le 31 ] || {
        printf 'Narrow prompt is too wide: %s\n' "$info"
        return 1
    }
    mkdir "$HOME/"'$(touch${IFS}INJECTED)'
    cd "$HOME/"'$(touch${IFS}INJECTED)'
    info=$(COLUMNS=200 dotfiles_prompt_info 0)
    [[ $info = *'$(touch${IFS}INJECTED)'* ]]
    assert test ! -e "$HOME/INJECTED"
    mkdir "$HOME/"$'control\033name'
    cd "$HOME/"$'control\033name'
    info=$(COLUMNS=200 dotfiles_prompt_info 0)
    [[ $info = *'control?name'* && $info != *$'\e'* ]]
    stub git 'if [ "$1" = rev-parse ]; then printf "true\n"; else exit 17; fi'
    info=$(COLUMNS=200 dotfiles_prompt_info 0)
    [[ $info = *'git:unavailable'* ]]
    stub git 'printf "fatal: unsafe repository\n" >&2; exit 128'
    info=$(COLUMNS=200 dotfiles_prompt_info 0)
    [[ $info = *'git:unavailable'* ]]
}

# Check both PROMPT_COMMAND array compatibility and idempotent re-sourcing.
bash_prompt_array() {
    install_core
    bash --noprofile --norc -ic '
        PROMPT_COMMAND=('\''printf "one\n" >>"$HOME/hooks"'\'' '\''printf "two\n" >>"$HOME/hooks"'\'')
        source "$HOME/.bashrc"
        source "$HOME/.bashrc"
        [[ ${PROMPT_COMMAND[0]} = _dotfiles_capture_status\;* ]]
        [[ ${#PROMPT_COMMAND[@]} = 2 ]]
        [[ ${PROMPT_COMMAND[1]} = *two* ]]
        false
        _dotfiles_capture_status
        [[ $_DOTFILES_LAST_STATUS = 1 ]]
        [[ $PS1 = *"\\n> "* ]]
    ' >"$CASE_DIR/out" 2>"$CASE_DIR/err"
}

# Verify color escapes remain nonprinting and branch/path text is never evaluated.
# The fixture path and child Bash script intentionally contain literal expansions.
# shellcheck disable=SC2016
bash_prompt_color() {
    install_core
    mkdir "$HOME/"'$(touch${IFS}INJECTED)'
    cd "$HOME/"'$(touch${IFS}INJECTED)'
    env -u NO_COLOR TERM=xterm bash --noprofile --norc -ic '
        source "$HOME/.bashrc"
        rendered=$(dotfiles_prompt_info 0)
        [[ $PS1 = *"\\e[1;34m"* && $PS1 = *"\\e[0m"* ]]
        [[ $PS1 = *"\\n> "* ]]
        [[ $rendered = *"touch"* ]]
        [[ ! -e "$HOME/INJECTED" ]]
        export NO_COLOR=""
        source "$HOME/.bashrc"
        [[ $PS1 != *"\\e"* ]]
    ' >"$CASE_DIR/out" 2>"$CASE_DIR/err"
}

# Verify native activation does not prepend a second virtual-environment prompt.
python_venv_prompt() {
    if ! command -v python3 >/dev/null 2>&1; then
        printf 'SKIP Python virtualenv activation: python3 unavailable\n'
        return 0
    fi
    install_core
    python3 -m venv --without-pip "$HOME/app-env"
    bash --noprofile --norc -ic '
        source "$HOME/.bashrc"
        source "$HOME/app-env/bin/activate"
        rendered=$(dotfiles_prompt_info 0)
        [[ $rendered = *"venv:app-env"* && $PS1 = *"\\n> "* ]]
        [[ $PS1 != "(app-env) "* ]]
        deactivate
        [[ $(dotfiles_prompt_info 0) != *"venv:app-env"* ]]
    ' >"$CASE_DIR/out" 2>"$CASE_DIR/err"
}

# Exercise PROMPT_COMMAND during genuine interactive input, not just direct calls.
bash_prompt_interactive() {
    install_core
    cd "$HOME"
    printf 'false\ntrue\nexit\n' |
        bash --noprofile --rcfile "$HOME/.bashrc" -i >"$CASE_DIR/terminal" 2>&1
    assert contains "$CASE_DIR/terminal" 'exit:1'
    assert grep -q '^> ' "$CASE_DIR/terminal"
    assert grep -qE '^[0-9]{2}:[0-9]{2}:[0-9]{2} ' "$CASE_DIR/terminal"
    assert test "$(grep -c 'exit:1' "$CASE_DIR/terminal")" -eq 1
}

# Exercise Zsh prompt expansion with a real divergent Git repository.
# Test input and child scripts deliberately retain literal shell expansions.
# shellcheck disable=SC2016
zsh_prompt() {
    install_core --profile zsh
    prompt_repository
    cd "$HOME/project"
    # Expansions belong to the child Zsh, not the Bash test runner.
    # shellcheck disable=SC2016
    "$ZSH_BIN" -f -ic '
        precmd_functions=(existing_hook)
        existing_hook() { print hook >>"$HOME/hooks" }
        source "$HOME/.zshrc"
        source "$HOME/.zshrc"
        [[ ${#precmd_functions} = 2 ]]
        false
        _dotfiles_zsh_prompt
        existing_hook
        rendered=$(print -P -- "$PROMPT")
        print -r -- "$rendered" >"$HOME/rendered"
        [[ $rendered = *$'"'"'\n> '"'"' ]]
        [[ $rendered != *$'"'"'\e'"'"'* ]]
        [[ $rendered = *"exit:1"* && $rendered = *"venv:app-env"* ]]
        [[ $rendered = *"git:main"* && $rendered = *"ahead:1"* && $rendered = *"behind:1"* ]]
        [[ $rendered = *" *"* && $rendered = *" ?"* ]]
        [[ $VIRTUAL_ENV_DISABLE_PROMPT = 1 ]]
        [[ $(cat "$HOME/hooks") = hook ]]
        true
        _dotfiles_zsh_prompt
        [[ $(print -P -- "$PROMPT") != *"exit:"* ]]
    ' >"$CASE_DIR/out" 2>"$CASE_DIR/err"
    assert grep -qE '^[0-9]{2}:[0-9]{2}:[0-9]{2} ' "$HOME/rendered"
    git -C "$HOME/project" checkout -qb '%F{red}-branch'
    # Expansions belong to the child Zsh.
    # shellcheck disable=SC2016
    "$ZSH_BIN" -f -ic '
        source "$HOME/.zshrc"
        true
        _dotfiles_zsh_prompt
        rendered=$(print -P -- "$PROMPT")
        [[ $rendered = *"git:%F{red}-branch"* ]]
        [[ $rendered != *$'"'"'\e'"'"'* ]]
    ' >"$CASE_DIR/percent-out" 2>"$CASE_DIR/percent-err"
    mkdir "$HOME/"'$(touch${IFS}INJECTED)%F{red}'
    cd "$HOME/"'$(touch${IFS}INJECTED)%F{red}'
    # Expansions belong to the child Zsh; the path is untrusted data.
    # shellcheck disable=SC2016
    "$ZSH_BIN" -f -ic '
        source "$HOME/.zshrc"
        true
        _dotfiles_zsh_prompt
        rendered=$(print -P -- "$PROMPT")
        [[ $rendered = *"touch"* && $rendered = *"%F{red}"* ]]
        [[ ! -e "$HOME/INJECTED" ]]
    ' >"$CASE_DIR/injection-out" 2>"$CASE_DIR/injection-err"
}

preserve_profile() {
    printf 'export NATIVE_PROFILE=kept\n' >"$HOME/.profile"
    install_core
    bash --noprofile --norc -c '. "$HOME/.bash_profile"; test "$NATIVE_PROFILE" = kept'
}
path_idempotence() {
    mkdir -p "$HOME/.local/bin" "$HOME/bin"
    . "$REPO/shell/env.sh"
    local before=$PATH
    . "$REPO/shell/env.sh"
    assert test "$PATH" = "$before"
    assert test "${PATH%%:*}" = "$HOME/.local/bin"
}
optional_aliases() {
    . "$REPO/.bash_aliases"
    reject alias cp
    reject alias df
    reject alias diff
    if command -v git >/dev/null; then
        assert test "$(alias gp)" = "alias gp='git push'"
    fi
}
function_validation() {
    . "$REPO/shell/functions.sh"
    reject genRandomText -1
    reject genRandomText '1;touch bad'
    reject genPasswd 0
    reject wpoxiy 0 2
    reject wpoxiy bad 2
    assert test "$(wpoxiy 30 10)" = '33.33%'
    assert test "$(genRandomText 8 | tr -d '\n' | wc -c)" -eq 8
    assert test "$(genRandomText 000018 | tr -d '\n' | wc -c)" -eq 18
}
backup_spaces() {
    . "$REPO/shell/functions.sh"
    local file=$CASE_DIR/a\ file before after
    printf 'content\n' >"$file"
    before=$(lbkp "$file")
    after=$(lbkp "$file")
    assert test "$before" != "$after"
    assert cmp "$file" "$before"
    assert cmp "$file" "$after"
    (
        cd "$CASE_DIR"
        printf 'leading\n' >./-notes
        lbkp -notes
    )
}
comparison_files() {
    . "$REPO/shell/functions.sh"
    printf 'b\na\n' >"$CASE_DIR/file a"
    printf 'c\na\n' >"$CASE_DIR/file b"
    commShowSimilar "$CASE_DIR/file a" "$CASE_DIR/file b" "$CASE_DIR/shared" >"$CASE_DIR/out"
    assert test "$(cat "$CASE_DIR/shared")" = a
    reject commShowSimilar "$CASE_DIR/file a" "$CASE_DIR/file b" "$CASE_DIR/shared"
}
headless_helpers() {
    . "$REPO/shell/functions.sh"
    assert test "$(ddg 'a & b')" = 'https://duckduckgo.com/?q=a%20%26%20b'
    reject monitorSize
    assert test "$(COLUMNS=12 printHr)" = '============'
    assert test "$(COLUMNS=000018 printHr | wc -L)" -eq 18
}
# shellcheck disable=SC2119 # myip deliberately accepts no arguments.
explicit_network_query() {
    . "$REPO/shell/functions.sh"
    stub ip 'printf "lo UNKNOWN 127.0.0.1/8\\n"'
    # shellcheck disable=SC2016 # Expanded when the fixture command runs.
    stub curl 'printf "queried\\n" >>"$HOME/public-query"; printf "203.0.113.1"'
    showIPS >"$CASE_DIR/local"
    assert test ! -e "$HOME/public-query"
    showIPS --public >"$CASE_DIR/public"
    assert contains "$CASE_DIR/public" 'Public IP: 203.0.113.1'
    assert test -f "$HOME/public-query"
    reject showIPS --public unexpected
    assert test "$(myip)" = '203.0.113.1'
    reject myip unexpected
    stub curl 'printf "lookup failed\\n" >&2; exit 22'
    reject myip >"$CASE_DIR/failed-ip"
    assert test ! -s "$CASE_DIR/failed-ip"
    stub curl 'printf "<html>error</html>"'
    reject myip >"$CASE_DIR/invalid-ip"
    assert test ! -s "$CASE_DIR/invalid-ip"
}
# shellcheck disable=SC2119 # cls and ports deliberately accept no arguments.
terminal_and_ports() {
    . "$REPO/shell/functions.sh"
    stub clear 'printf "screen cleared"; exit 0'
    cls >"$CASE_DIR/clear"
    assert test "$(cat "$CASE_DIR/clear")" = $'screen cleared\e[3J'
    stub clear 'exit 1'
    reject cls >"$CASE_DIR/failed-clear"
    assert test ! -s "$CASE_DIR/failed-clear"
    stub ss 'printf "listening sockets\\n"'
    assert test "$(ports)" = 'listening sockets'
    stub ss 'printf "socket query failed\\n" >&2; exit 1'
    reject ports
    reject cls unexpected
    reject ports unexpected
}
directory_search_helpers() {
    . "$REPO/shell/functions.sh"
    mkdir "$HOME/Mixed Case Directory" "$HOME/-leading"
    printf 'content\n' >"$HOME/Mixed Case File"
    (
        cd "$HOME"
        assert test "$(fd 'mixed case')" = './Mixed Case Directory'
        assert test "$(ff 'mixed case')" = './Mixed Case File'
        dirsize -leading >"$CASE_DIR/size"
        assert contains "$CASE_DIR/size" '-leading'
        reject dirsize 'Mixed Case File'
        reject dirsize missing
        reject dirsize
        reject fd ''
        reject ff
        reject ff one two
    )
}
service_diagnostics() {
    . "$REPO/shell/functions.sh"
    # shellcheck disable=SC2016 # Fixture state belongs to the test HOME.
    stub journalctl 'printf "%s\\n" "$@" >"$HOME/journal-args"; printf "recent warning\\n"'
    # shellcheck disable=SC2016 # Expanded by the fixture's Bash.
    stub systemctl 'if [[ "${!#}" == missing.service ]]; then
        printf "LoadState=not-found\\n"
    else printf "LoadState=loaded\\nActiveState=failed\\nNRestarts=3\\n"; fi'
    svcdiag app.service 000010 >"$CASE_DIR/service"
    assert contains "$CASE_DIR/service" 'ActiveState=failed'
    assert contains "$CASE_DIR/service" 'recent warning'
    assert contains "$HOME/journal-args" '--lines=10'
    assert contains "$HOME/journal-args" '--since=24 hours ago'
    reject svcdiag missing.service
    reject svcdiag '*.service'
    reject svcdiag app.service 0
    reject svcdiag app.service ''
    stub journalctl 'printf "permission denied\\n" >&2; exit 1'
    reject svcdiag app.service
    stub systemctl 'printf "manager unavailable\\n" >&2; exit 1'
    reject svcdiag app.service
}
application_network_diagnostics() {
    . "$REPO/shell/functions.sh"
    stub ss '[[ "$*" == "-lntup sport = :443" ]] || exit 99; printf "listener owner\\n"'
    assert test "$(portwho 000443)" = 'listener owner'
    reject portwho 0
    reject portwho 65536
    reject portwho '443;id'
    # shellcheck disable=SC2016 # Capture the child command's arguments.
    stub curl 'printf "%s\\n" "$@" >"$HOME/http-args"
        printf "status=200\\nredirects=0\\nconnect_seconds=0.01\\ntotal_seconds=0.02\\n"'
    httpcheck https://example.invalid/health >"$CASE_DIR/http"
    assert contains "$CASE_DIR/http" 'status=200'
    assert test "$(head -n 1 "$HOME/http-args")" = --disable
    assert test "$(grep -A 1 -x -- '--connect-timeout' "$HOME/http-args")" = $'--connect-timeout\n5'
    assert test "$(grep -A 1 -x -- '--max-time' "$HOME/http-args")" = $'--max-time\n15'
    assert test "$(grep -A 1 -x -- '--max-redirs' "$HOME/http-args")" = $'--max-redirs\n5'
    assert test "$(grep -A 1 -x -- '--proto-redir' "$HOME/http-args")" = $'--proto-redir\n=http,https'
    reject contains "$HOME/http-args" '--insecure'
    reject httpcheck file:///etc/passwd
    reject httpcheck https://
    stub curl 'printf "status=503\\n"; printf "HTTP failed\\n" >&2; exit 22'
    local rc=0
    httpcheck https://example.invalid/health || rc=$?
    assert test "$rc" -eq 22
}
# shellcheck disable=SC2119 # toolchain deliberately accepts no arguments.
compiler_diagnostics() {
    . "$REPO/shell/functions.sh"
    stub gcc 'printf "fixture compiler 1.0\\nextra version details\\n"'
    stub make 'printf "fixture builder 1.0\\n"'
    # shellcheck disable=SC2016 # The fixture checks its own environment.
    stub go '[[ "$*" == version && "$GOTOOLCHAIN" == local ]] || exit 99; printf "fixture Go\\n"'
    # shellcheck disable=SC2016 # The fixture checks its own environment.
    stub rustc '[[ "$*" == --version && "$RUSTUP_AUTO_INSTALL" == 0 ]] || exit 99; printf "fixture Rust\\n"'
    stub javac '[[ "$*" == -version ]] || exit 99; printf "fixture Java\\n" >&2'
    ln -s "$(command -v bash)" "$CASE_DIR/stub/bash"
    mkdir "$CASE_DIR/second"
    cp "$CASE_DIR/stub/gcc" "$CASE_DIR/second/gcc"
    PATH=$CASE_DIR/stub:$CASE_DIR/second toolchain >"$CASE_DIR/toolchain"
    assert contains "$CASE_DIR/toolchain" "$CASE_DIR/stub/gcc"
    assert contains "$CASE_DIR/toolchain" "$CASE_DIR/second/gcc"
    assert contains "$CASE_DIR/toolchain" 'fixture compiler 1.0'
    reject contains "$CASE_DIR/toolchain" 'extra version details'
    stub gcc 'printf "compiler unavailable\\n" >&2; exit 1'
    # shellcheck disable=SC2016 # Expanded by the isolated child Bash.
    reject env PATH="$CASE_DIR/stub" bash -c '. "$1"; toolchain' _ "$REPO/shell/functions.sh" >"$CASE_DIR/broken-toolchain"
    assert contains "$CASE_DIR/broken-toolchain" 'fixture builder 1.0'
    reject toolchain unexpected
}
elf_diagnostics() {
    . "$REPO/shell/functions.sh"
    local binary=$HOME/a\ binary
    printf '#!/bin/sh\ntouch "%s/executed"\n' "$HOME" >"$binary"
    chmod +x "$binary"
    stub file 'printf "fixture ELF metadata\\n"'
    stub readelf 'printf "Machine: fixture\\nNEEDED: libc\\nRUNPATH: /opt/app/lib\\n"'
    elfinfo "$binary" >"$CASE_DIR/elf"
    assert contains "$CASE_DIR/elf" 'RUNPATH: /opt/app/lib'
    assert test ! -e "$HOME/executed"
    reject elfinfo "$HOME/nonexistent"
    stub readelf 'printf "not an ELF file\\n" >&2; exit 1'
    reject elfinfo "$binary"
    assert test ! -e "$HOME/executed"
}
build_metadata() {
    . "$REPO/shell/functions.sh"
    local directory=$HOME/a\ project
    mkdir "$directory"
    # shellcheck disable=SC2016 # Literal Make syntax must never be evaluated.
    printf '$(shell touch "%s/executed")\n' "$HOME" >"$directory/Makefile"
    printf '#!/bin/sh\ntouch "%s/executed"\n' "$HOME" >"$directory/configure"
    chmod +x "$directory/configure"
    touch "$directory/CMakeLists.txt" "$directory/Cargo.toml" "$directory/pyproject.toml"
    buildinfo "$directory" >"$CASE_DIR/buildinfo"
    assert contains "$CASE_DIR/buildinfo" "$directory/Makefile"
    assert contains "$CASE_DIR/buildinfo" "$directory/configure"
    assert contains "$CASE_DIR/buildinfo" "$directory/pyproject.toml"
    assert test "$(wc -l <"$CASE_DIR/buildinfo")" -eq 5
    assert test ! -e "$HOME/executed"
    (cd "$directory" && buildinfo) >"$CASE_DIR/buildinfo-default"
    assert contains "$CASE_DIR/buildinfo-default" ./Cargo.toml
    reject buildinfo "$HOME/missing"
    reject buildinfo "$HOME" extra
    reject buildinfo "$HOME"
}
# shellcheck disable=SC2016 # The explicit build command expands its own arguments.
build_logging() {
    . "$REPO/shell/functions.sh"
    cd "$CASE_DIR"
    export XDG_STATE_HOME=$HOME/state\ directory
    local before options log rc mode
    umask 027
    before=$(umask)
    options=$(set +o)
    # shellcheck disable=SC2094 # The child polls this stream to prove live output.
    buildrun bash -c '
        printf "%s\n" "$1"
        printf "stderr-message\n" >&2
        printf "stream-ready\n"
        for ((i=0; i<100; i++)); do
            grep -q stream-ready "$2" && exit 0
            sleep 0.02
        done
        exit 99
    ' _ 'literal * ; $(touch should-not-exist)' "$CASE_DIR/build-output" >"$CASE_DIR/build-output"
    log=$(find "$XDG_STATE_HOME/dotfiles/builds" -type f)
    assert test "$(stat -c %a "$log")" = 600
    assert test "$(stat -c %a "$XDG_STATE_HOME/dotfiles/builds")" = 700
    assert contains "$log" 'literal * ; $(touch should-not-exist)'
    assert contains "$log" stderr-message
    assert contains "$log" 'END exit=0 elapsed_seconds='
    assert contains "$CASE_DIR/build-output" stderr-message
    assert test ! -e should-not-exist
    assert test "$(umask)" = "$before"
    assert test "$(set +o)" = "$options"
    for mode in on off; do
        if [ "$mode" = on ]; then set -o pipefail; else set +o pipefail; fi
        rc=0
        buildrun bash -c 'exit 7' || rc=$?
        assert test "$rc" -eq 7
    done
    rc=0
    buildrun "$CASE_DIR/nonexistent-command" || rc=$?
    assert test "$rc" -eq 127
    reject buildrun
    assert test "$(find "$XDG_STATE_HOME/dotfiles/builds" -type f | wc -l)" -eq 4
}
# shellcheck disable=SC2016 # Test-owned command and logger fixtures.
build_logging_failures() {
    . "$REPO/shell/functions.sh"
    export XDG_STATE_HOME=$HOME/state
    mkdir -p "$XDG_STATE_HOME/dotfiles"
    chmod 755 "$XDG_STATE_HOME/dotfiles"
    reject buildrun touch "$HOME/executed"
    assert test ! -e "$HOME/executed"
    chmod 700 "$XDG_STATE_HOME/dotfiles"
    mkdir "$HOME/elsewhere"
    ln -s "$HOME/elsewhere" "$XDG_STATE_HOME/dotfiles/builds"
    reject buildrun touch "$HOME/executed"
    assert test ! -e "$HOME/executed"
    rm "$XDG_STATE_HOME/dotfiles/builds"
    stub tee 'cat >/dev/null; exit 73'
    local rc=0
    buildrun true 2>"$CASE_DIR/log-error" || rc=$?
    assert test "$rc" -eq 1
    assert contains "$CASE_DIR/log-error" 'build output logging failed'
    rc=0
    buildrun bash -c 'exit 7' || rc=$?
    assert test "$rc" -eq 7
    stub tee '/usr/bin/tee "$@"; chmod 400 -- "${!#}"'
    reject buildrun true 2>"$CASE_DIR/footer-error"
    assert contains "$CASE_DIR/footer-error" 'cannot complete build log'
    touch "$HOME/unwritable-log"
    chmod 400 "$HOME/unwritable-log"
    stub mktemp 'printf "%s\n" "$HOME/unwritable-log"'
    reject buildrun touch "$HOME/executed"
    assert test ! -e "$HOME/executed"
}

# Construct procfs and a cgroup-v2 hierarchy, including an escaped mount name.
resource_fixture() {
    RESOURCE_PROC=$CASE_DIR/proc
    RESOURCE_GROUP=$CASE_DIR/cgroup\ space
    mkdir -p "$RESOURCE_PROC/self" "$RESOURCE_GROUP/parent/child"
    printf 'MemTotal: 8388608 kB\nMemAvailable: 6291456 kB\nMemFree: 131072 kB\n' >"$RESOURCE_PROC/meminfo"
    printf '0::/parent/child\n' >"$RESOURCE_PROC/self/cgroup"
    printf '1 0 0:1 / %s rw - cgroup2 cgroup rw\n' \
        "${RESOURCE_GROUP// /\\040}" >"$RESOURCE_PROC/self/mountinfo"
}
build_resources_v2() {
    . "$REPO/shell/functions.sh"
    resource_fixture
    printf 'max 100000\n' >"$RESOURCE_GROUP/parent/child/cpu.max"
    printf '250000 100000\n' >"$RESOURCE_GROUP/parent/cpu.max"
    printf '4294967296\n' >"$RESOURCE_GROUP/parent/memory.max"
    printf '3221225472\n' >"$RESOURCE_GROUP/parent/memory.current"
    printf 'max\n' >"$RESOURCE_GROUP/parent/child/memory.max"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '2 1073741824'
    printf '75000 100000\n' >"$RESOURCE_GROUP/cpu.max"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '1 1073741824'
    printf '5368709120\n' >"$RESOURCE_GROUP/parent/memory.current"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '1 0'
    printf '0::/\n' >"$RESOURCE_PROC/self/cgroup"
    printf '1 0 0:1 /namespace/root %s rw - cgroup2 cgroup rw\n' \
        "${RESOURCE_GROUP// /\\040}" >"$RESOURCE_PROC/self/mountinfo"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '1 6442450944'
}
build_resources_v1() {
    . "$REPO/shell/functions.sh"
    resource_fixture
    mkdir -p "$RESOURCE_GROUP/cpu/tasks/child" "$RESOURCE_GROUP/memory/tasks/child"
    printf '2:cpu,cpuacct:/namespace/tasks/child\n3:memory:/namespace/tasks/child\n' >"$RESOURCE_PROC/self/cgroup"
    printf '1 0 0:1 /namespace %s/cpu rw - cgroup cgroup rw,cpu,cpuacct\n' \
        "${RESOURCE_GROUP// /\\040}" >"$RESOURCE_PROC/self/mountinfo"
    printf '2 0 0:2 /namespace %s/memory rw - cgroup cgroup rw,memory\n' \
        "${RESOURCE_GROUP// /\\040}" >>"$RESOURCE_PROC/self/mountinfo"
    printf '%s\n' -1 >"$RESOURCE_GROUP/cpu/cpu.cfs_quota_us"
    printf '100000\n' >"$RESOURCE_GROUP/cpu/cpu.cfs_period_us"
    printf '300000\n' >"$RESOURCE_GROUP/cpu/tasks/cpu.cfs_quota_us"
    printf '100000\n' >"$RESOURCE_GROUP/cpu/tasks/cpu.cfs_period_us"
    printf '9223372036854771712\n' >"$RESOURCE_GROUP/memory/memory.limit_in_bytes"
    printf '1073741824\n' >"$RESOURCE_GROUP/memory/memory.usage_in_bytes"
    printf '3221225472\n' >"$RESOURCE_GROUP/memory/tasks/memory.limit_in_bytes"
    printf '1073741824\n' >"$RESOURCE_GROUP/memory/tasks/memory.usage_in_bytes"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '3 2147483648'
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 2)" = '2 2147483648'
}
build_resource_errors() {
    . "$REPO/shell/functions.sh"
    resource_fixture
    printf '0 100000\n' >"$RESOURCE_GROUP/cpu.max"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
    printf 'max 100000 extra\n' >"$RESOURCE_GROUP/cpu.max"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
    printf 'max 100000\n' >"$RESOURCE_GROUP/cpu.max"
    printf 'invalid\n' >"$RESOURCE_GROUP/memory.max"
    printf '0\n' >"$RESOURCE_GROUP/memory.current"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
    printf '1048576\n' >"$RESOURCE_GROUP/memory.max"
    chmod 000 "$RESOURCE_GROUP/memory.current"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
    chmod 600 "$RESOURCE_GROUP/memory.current"
    printf '0::/../escape\n' >"$RESOURCE_PROC/self/cgroup"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
    printf '0::/missing\n' >"$RESOURCE_PROC/self/cgroup"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
    : >"$RESOURCE_PROC/self/cgroup"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '8 6442450944'
    printf 'MemTotal: 8388608 kB\nMemFree: 131072 kB\n' >"$RESOURCE_PROC/meminfo"
    assert test "$(dotfiles_build_resources "$RESOURCE_PROC" 8)" = '8 134217728'
    printf 'MemTotal: 8388608 kB\nMemAvailable: invalid kB\n' >"$RESOURCE_PROC/meminfo"
    reject dotfiles_build_resources "$RESOURCE_PROC" 8
}
# shellcheck disable=SC2119,SC2016 # No-argument report and test-owned nproc fixture.
build_job_budgets() {
    . "$REPO/shell/functions.sh"
    local fixture_resources='8 6442450944'
    dotfiles_build_resources() { printf '%s\n' "$fixture_resources"; }
    stub nproc '[[ ! ${OMP_NUM_THREADS+x} && ! ${OMP_THREAD_LIMIT+x} ]] || exit 99; printf "8\n"'
    assert test "$(OMP_NUM_THREADS=99 OMP_THREAD_LIMIT=1 buildjobs)" = 6
    assert test "$(buildjobs 512)" = 8
    assert test "$(buildjobs 002048)" = 3
    fixture_resources='8 1048575'
    assert test "$(buildjobs 1 2>"$CASE_DIR/low-memory")" = 1
    assert contains "$CASE_DIR/low-memory" 'below one job budget'
    reject buildjobs 0
    reject buildjobs 1000000
    reject buildjobs 1 extra
}
# shellcheck disable=SC2016 # Positional arguments are expanded by the child Bash.
package_ownership() {
    . "$REPO/shell/functions.sh"
    stub dpkg-query 'printf "%s\\n" "$@"'
    stub rpm 'printf "%s\\n" "$@"'
    stub pacman 'printf "%s\\n" "$@"'
    local file=$HOME/a\ file manager
    assert test "$(DOTFILES_PACKAGE_MANAGER=apt pkgowner "$file" | tail -n 1)" = "$file"
    for manager in rpm dnf yum zypper; do
        assert test "$(DOTFILES_PACKAGE_MANAGER=$manager pkgowner "$file" | head -n 1)" = -qf
    done
    assert test "$(DOTFILES_PACKAGE_MANAGER=pacman pkgowner "$file" | head -n 1)" = -Qo
    assert test "$(DOTFILES_PACKAGE_MANAGER=apt pkgowner "$HOME/a*[b]?" | tail -n 1)" = "$HOME/a\\*\\[b\\]\\?"
    reject env DOTFILES_PACKAGE_MANAGER=unknown bash -c '. "$1"; pkgowner "$2"' _ "$REPO/shell/functions.sh" "$file"
    stub dpkg-query 'printf "no package owns this path\\n" >&2; exit 1'
    reject env DOTFILES_PACKAGE_MANAGER=apt bash -c '. "$1"; pkgowner "$2"' _ "$REPO/shell/functions.sh" "$file"
}
# shellcheck disable=SC2119,SC2016 # No-argument reports and child Bash fixtures.
container_diagnostics() {
    . "$REPO/shell/functions.sh"
    stub docker 'printf "%s\\n" "$@"'
    stub podman 'printf "%s\\n" "$@"'
    unset DOTFILES_CONTAINER_RUNTIME
    reject cps
    reject env DOTFILES_CONTAINER_RUNTIME=unknown bash -c '. "$1"; cps' _ "$REPO/shell/functions.sh"
    local runtime
    for runtime in docker podman; do
        export DOTFILES_CONTAINER_RUNTIME=$runtime
        cps >"$CASE_DIR/containers"
        assert contains "$CASE_DIR/containers" '--all'
        assert contains "$CASE_DIR/containers" '{{.Status}}'
        cstats 'app-name' >"$CASE_DIR/stats"
        assert contains "$CASE_DIR/stats" '--no-stream'
        assert test "$(tail -n 1 "$CASE_DIR/stats")" = app-name
        clogs app-name >"$CASE_DIR/logs"
        assert contains "$CASE_DIR/logs" '--timestamps'
        assert contains "$CASE_DIR/logs" 200
        reject contains "$CASE_DIR/logs" '--follow'
        clogs --follow app-name 000010 >"$CASE_DIR/logs"
        assert contains "$CASE_DIR/logs" '--follow'
        assert contains "$CASE_DIR/logs" 10
        cinfo '--literal-container' >"$CASE_DIR/info"
        assert contains "$CASE_DIR/info" 'container'
        assert contains "$CASE_DIR/info" 'inspect'
        assert contains "$CASE_DIR/info" 'oom_killed={{.State.OOMKilled}}'
        assert contains "$CASE_DIR/info" 'nano_cpus={{.HostConfig.NanoCpus}}'
        assert test "$(tail -n 2 "$CASE_DIR/info")" = $'--\n--literal-container'
        reject grep -qE 'Config[.](Env|Cmd|Labels)|json [.]' "$CASE_DIR/info"
        assert test "$(cusage)" = $'system\ndf'
    done
    reject clogs app-name ''
    reject clogs app-name 10001
    reject clogs --follow
    reject cstats ''
    reject cinfo ''
    reject cinfo app extra
    reject cusage prune
    ln -s "$(command -v bash)" "$CASE_DIR/stub/bash"
    mv "$CASE_DIR/stub/podman" "$CASE_DIR/stub/hidden-podman"
    env -u DOTFILES_CONTAINER_RUNTIME PATH="$CASE_DIR/stub" \
        bash -c '. "$1"; cps' _ "$REPO/shell/functions.sh" >"$CASE_DIR/auto-docker"
    mv "$CASE_DIR/stub/docker" "$CASE_DIR/stub/hidden-docker"
    reject env -u DOTFILES_CONTAINER_RUNTIME PATH="$CASE_DIR/stub" \
        bash -c '. "$1"; cps' _ "$REPO/shell/functions.sh"
    mv "$CASE_DIR/stub/hidden-podman" "$CASE_DIR/stub/podman"
    env -u DOTFILES_CONTAINER_RUNTIME PATH="$CASE_DIR/stub" \
        bash -c '. "$1"; cps' _ "$REPO/shell/functions.sh" >"$CASE_DIR/auto-podman"
    mv "$CASE_DIR/stub/hidden-docker" "$CASE_DIR/stub/docker"
    stub podman 'printf "runtime unavailable\\n" >&2; exit 125'
    local rc=0
    cps || rc=$?
    assert test "$rc" -eq 125
    reject cstats
    reject clogs app-name
    reject cinfo app-name
    reject cusage
}
extract_spaces() {
    . "$REPO/shell/functions.sh"
    mkdir "$CASE_DIR/input" "$CASE_DIR/output"
    printf 'hello\n' >"$CASE_DIR/input/file with spaces"
    tar -cf "$CASE_DIR/archive with spaces.tar" -C "$CASE_DIR/input" .
    extract -C "$CASE_DIR/output" "$CASE_DIR/archive with spaces.tar"
    assert contains "$CASE_DIR/output/archive with spaces.tar.extracted/file with spaces" hello
    reject extract -C "$CASE_DIR/output" "$CASE_DIR/archive with spaces.tar"
    assert test -f "$CASE_DIR/archive with spaces.tar"
}
disk_report() {
    bash "$REPO/bin/diskSpace.sh" "$HOME" >"$CASE_DIR/out"
    assert contains "$CASE_DIR/out" '% used'
    reject contains "$CASE_DIR/out" $'\e'
    printf 'bar_width=invalid\n' >"$CASE_DIR/invalid"
    reject env DOTFILES_MONITOR_CONFIG="$CASE_DIR/invalid" bash "$REPO/bin/diskSpace.sh"
}
service_report() {
    stub systemctl 'case "$*" in
        show-environment) exit 0 ;;
        *ssh.service) printf "LoadState=not-found\\nActiveState=inactive\\n" ;;
        *sshd.service) printf "LoadState=loaded\\nActiveState=active\\n" ;;
        *redis.service) printf "LoadState=loaded\\nActiveState=failed\\n" ;;
        *) printf "LoadState=not-found\\nActiveState=inactive\\n" ;;
    esac'
    bash "$REPO/bin/systemStatus.sh" >"$CASE_DIR/out"
    assert grep -qE '^SSH +active$' "$CASE_DIR/out"
    assert grep -qE '^Redis +failed$' "$CASE_DIR/out"
    assert grep -qE '^Docker +missing$' "$CASE_DIR/out"
    bash "$REPO/showServices.sh" >"$CASE_DIR/compat"
    assert cmp "$CASE_DIR/out" "$CASE_DIR/compat"
}
xdg_directories() {
    export XDG_CONFIG_HOME=$HOME/settings
    export XDG_STATE_HOME=$HOME/state
    install_core
    assert test -L "$HOME/settings/dotfiles/env.sh"
    assert test -f "$HOME/state/dotfiles/install.log"
    bash --noprofile --norc -c '. "$HOME/.bash_profile"; test "$XDG_CONFIG_HOME" = "$HOME/settings"'
    "$HOME/.local/bin/diskSpace" "$HOME"
    bash "$REPO/install.sh" uninstall --target "$HOME"
    assert test ! -L "$HOME/.bashrc"
    export XDG_CONFIG_HOME=$CASE_DIR/outside
    reject install_core
}
cached_updates() {
    . "$REPO/shell/functions.sh"
    stub apt-get '[[ "$*" == "-s -o Debug::NoLocking=1 upgrade" ]] || exit 99
        printf "Inst package-a [1] (2 repo)\\nInst package-b [1] (2 repo)\\n"'
    stub dnf '[[ "$*" == "--cacheonly -q check-update" ]] || exit 99
        printf "package-a.x86_64 2 repo\\npackage-b.noarch 2 repo\\n"; exit 100'
    stub zypper '[[ "$*" == "--xmlout --non-interactive --no-refresh list-updates" ]] || exit 99
        printf "<update name=\"package-a\" edition=\"2\"/>\\n<update name=\"package-b\"/>\\n"'
    stub pacman '[[ "$*" == "-Qu" ]] || exit 99
        printf "package-a 1 -> 2\\npackage-b 1 -> 2\\n"'
    local manager
    for manager in apt dnf zypper pacman; do
        printf 'Checking cached query: %s\n' "$manager"
        assert test "$(DOTFILES_PACKAGE_MANAGER=$manager showNUp)" = 2
        assert test "$(DOTFILES_PACKAGE_MANAGER=$manager showUp | wc -l)" -eq 2
    done
    stub pacman 'echo "database unreadable" >&2; exit 1'
    # shellcheck disable=SC2016 # The child Bash expands its own positional argument.
    reject env DOTFILES_PACKAGE_MANAGER=pacman bash -c '. "$1"; showNUp' _ "$REPO/shell/functions.sh"
    stub pacman 'exit 1'
    assert test "$(DOTFILES_PACKAGE_MANAGER=pacman showNUp)" = 0
}
interrupted_journal() {
    install_core
    local id dir
    id=$(run_id)
    dir=$HOME/.local/state/dotfiles/runs/$id
    # Simulate interruption after backup but before the new object is installed.
    mkdir "$HOME/.unrelated"
    printf 'original\n' >"$dir/backup/interrupted"
    mkdir -p "$dir/new"
    ln -s "$REPO/.bashrc" "$dir/new/999"
    mv "$dir/backup/interrupted" "$dir/backup/999"
    printf '999\tinterrupted-file\t1\tlink:%s/.bashrc\n' "$REPO" >>"$dir/manifest.tsv"
    bash "$REPO/install.sh" restore "$id" --target "$HOME"
    assert contains "$HOME/interrupted-file" original
    assert test -d "$HOME/.unrelated"
}
changed_copy_restore() {
    install_core
    printf '# local change\n' >>"$HOME/.config/dotfiles/monitor.conf"
    reject bash "$REPO/install.sh" uninstall --target "$HOME"
    assert contains "$HOME/.config/dotfiles/monitor.conf" '# local change'
}
restore_special_object() {
    install_core
    rm "$HOME/.bashrc"
    mkfifo "$HOME/.bashrc"
    reject bash "$REPO/install.sh" uninstall --target "$HOME"
    assert test -p "$HOME/.bashrc"
}
interrupted_restore() {
    mkdir "$HOME/.bashrc"
    printf 'original\n' >"$HOME/.bashrc/settings"
    install_core --replace
    local id dir index
    id=$(run_id)
    dir=$HOME/.local/state/dotfiles/runs/$id
    index=$(awk -F '\t' '$2 == ".bashrc" { print $1 }' "$dir/manifest.tsv")
    touch "$dir/restoring-$index"
    rm "$HOME/.bashrc"
    mv "$dir/backup/$index" "$HOME/.bashrc"
    printf 'edited after restore\n' >>"$HOME/.bashrc/settings"
    bash "$REPO/install.sh" restore "$id" --target "$HOME"
    assert contains "$HOME/.bashrc/settings" 'edited after restore'
    assert test -f "$dir/restored"
}
minimal_startup() {
    install_core
    bash --noprofile --norc -ic '
        command() {
            case "$*" in
                "-v dircolors"|"-v git"|"-v vim"|"-v vi"|"-v colordiff"|"-v pydf"|"-v rsync"|"-v bc"|"-v lsblk") return 1 ;;
                *) builtin command "$@" ;;
            esac
        }
        source "$HOME/.bashrc"
        type extract
        ! alias cp
    ' >"$CASE_DIR/out" 2>"$CASE_DIR/err"
    reject contains "$CASE_DIR/err" 'command not found'
}
missing_service_manager() {
    stub systemctl 'exit 1'
    reject bash "$REPO/bin/systemStatus.sh"
}
vim_baseline() {
    install_core --profile development
    (
        cd "$HOME"
        vim -Nu "$HOME/.vimrc" -i NONE -n -es -c 'source ~/.vimrc' -c 'qa!'
    )
}
zsh_baseline() {
    install_core --profile zsh
    resource_fixture
    export RESOURCE_PROC
    printf '250000 100000\n' >"$RESOURCE_GROUP/parent/cpu.max"
    printf '2147483648\n' >"$RESOURCE_GROUP/parent/memory.max"
    printf '1073741824\n' >"$RESOURCE_GROUP/parent/memory.current"
    mkdir "$HOME/logger-failure"
    printf '#!/bin/sh\ncat >/dev/null\nexit 73\n' >"$HOME/logger-failure/tee"
    chmod +x "$HOME/logger-failure/tee"
    # shellcheck disable=SC2016 # Expanded by the fixture's Bash.
    stub curl 'case "${!#}" in
        *api.ipify.org) printf "203.0.113.1" ;;
        *) printf "status=200\\n" ;;
    esac'
    stub clear 'printf "cleared"'
    stub ss 'printf "listeners"'
    stub systemctl 'printf "LoadState=loaded\\nActiveState=active\\n"'
    stub journalctl 'printf "recent warning\\n"'
    stub gcc 'printf "fixture compiler\\n"'
    stub file 'printf "ELF metadata\\n"'
    stub readelf 'printf "NEEDED: libc\\n"'
    stub dpkg-query 'printf "%s\\n" "$@"'
    stub docker 'printf "%s\\n" "$@"'
    stub podman 'printf "%s\\n" "$@"'
    # Expansions belong to the child Zsh, not the Bash test runner.
    # shellcheck disable=SC2016
    "$ZSH_BIN" -f -ic '
        setopt ERR_EXIT
        source "$HOME/.zshrc"
        export XDG_CACHE_HOME="$HOME/custom-cache"
        source "$HOME/.zshrc"
        [[ -d "$XDG_CACHE_HOME/dotfiles" ]]
        [[ $(stat -c %a "$XDG_CACHE_HOME/dotfiles") = 700 ]]
        whence extract
        ddg "a & b"
        [[ $(genRandomText 000005) = [A-Z][A-Z][A-Z][A-Z][A-Z] ]]
        [[ $(wpoxiy 8 2) = 25.00% ]]
        [[ $(showGroups | wc -l) -ge 1 ]]
        [[ $(printHr | wc -L) -gt 0 ]]
        [[ $(DOTFILES_PACKAGE_MANAGER=unsupported showNUp 2>/dev/null) = "" ]]
        [[ $(myip) = 203.0.113.1 ]]
        [[ $(ports) = listeners ]]
        [[ $(cls) = $'"'"'cleared\e[3J'"'"' ]]
        mkdir "$HOME/Find Me"
        printf "content\n" >"$HOME/Find Me.txt"
        cd "$HOME"
        [[ $(fd "find me") = "./Find Me" ]]
        [[ $(ff "find me") = "./Find Me.txt" ]]
        dirsize "Find Me" >/dev/null
        [[ $(portwho 00443) = listeners ]]
        [[ $(httpcheck https://example.invalid/health) = status=200 ]]
        [[ $(svcdiag app.service 000010) = *"recent warning"* ]]
        [[ $(toolchain) = *"fixture compiler"* ]]
        elfinfo "Find Me.txt" >/dev/null
        [[ $(DOTFILES_PACKAGE_MANAGER=apt pkgowner "$HOME/a*[b]?" | tail -n 1) = "$HOME/a\\*\\[b\\]\\?" ]]
        if cps >/dev/null 2>&1; then exit 1; fi
        export DOTFILES_CONTAINER_RUNTIME=podman
        [[ $(cps) = *"{{.Status}}"* ]]
        [[ $(cstats app) = *--no-stream* ]]
        [[ $(clogs --follow app 000010) = *--follow* ]]
        [[ $(cinfo app) = *"nano_cpus={{.HostConfig.NanoCpus}}"* ]]
        [[ $(cusage) = $'"'"'system\ndf'"'"' ]]
        touch "$HOME/Makefile"
        [[ $(buildinfo "$HOME") = *Makefile* ]]
        buildrun printf "%s\n" "a quoted argument" >"$HOME/build-output"
        [[ $(cat "$HOME/build-output") = "a quoted argument" ]]
        setopt PIPE_FAIL
        rc=0
        buildrun sh -c "exit 7" || rc=$?
        [[ $rc = 7 ]]
        unsetopt PIPE_FAIL
        rc=0
        buildrun sh -c "exit 9" || rc=$?
        [[ $rc = 9 ]]
        [[ ! -o PIPE_FAIL ]]
        rc=0
        PATH="$HOME/logger-failure:$PATH" buildrun true || rc=$?
        [[ $rc = 1 ]]
        [[ $(dotfiles_build_resources "$RESOURCE_PROC" 8) = "2 1073741824" ]]
        dotfiles_build_resources() { print -r -- "8 2147483648" }
        [[ $(buildjobs) = 2 ]]
    ' >"$CASE_DIR/out"
    assert contains "$CASE_DIR/out" extract
    assert contains "$CASE_DIR/out" 'a%20%26%20b'
}

test_case 'dry run writes nothing' dry_run
test_case 'clean installation and private logging' clean_install
test_case 'second installation is idempotent' idempotent_install
test_case 'conflicts are skipped, backed up and restored explicitly' conflicts_backup_restore
test_case 'uninstall removes only managed objects' uninstall_clean
test_case 'restore refuses changed user files' preserve_local_edits
test_case 'directory conflicts are backed up without data loss' directory_backup
test_case 'broken original symlinks are preserved' broken_symlink
test_case 'symlinked destination parents cannot escape target' reject_parent_symlink
test_case 'explicit target is honoured' explicit_target
test_case 'custom XDG paths stay inside the selected home' xdg_directories
test_case 'source checkout with spaces and arbitrary cwd' source_with_spaces
test_case 'target home with spaces' target_with_spaces
test_case 'mutable application settings are preserved' seed_preservation
test_case 'all profiles and inactive mail example' all_profiles
test_case 'invalid arguments are rejected' argument_validation
test_case 'installation never needs network access' no_network
test_case 'unsafe logging prevents installation' log_failure
test_case 'an interrupted installation journal can be restored' interrupted_journal
test_case 'changed copied settings are not deleted by restore' changed_copy_restore
test_case 'restore refuses unexpected special objects' restore_special_object
test_case 'an interrupted restore preserves recovered originals' interrupted_restore
test_case 'noninteractive Bash startup has no effects' noninteractive_startup
test_case 'interactive Bash starts and reloads without optional dependencies' interactive_startup
test_case 'Bash prompt renders status, Git, venv and existing hook' bash_prompt
test_case 'prompt handles clean/detached repositories, width and literal paths' prompt_details
test_case 'Bash prompt preserves array hooks on reload' bash_prompt_array
test_case 'Bash prompt colour and untrusted text remain safe' bash_prompt_color
test_case 'Python venv activation retains the two-line prompt' python_venv_prompt
test_case 'Bash prompt reports failure across interactive commands' bash_prompt_interactive
test_case 'startup tolerates missing optional tools' minimal_startup
test_case 'native .profile remains active' preserve_profile
test_case 'PATH ordering and idempotence' path_idempotence
test_case 'standard commands keep their semantics' optional_aliases
test_case 'function argument and numeric validation' function_validation
test_case 'unique backups support spaces and leading hyphens' backup_spaces
test_case 'file comparisons keep data separate from errors' comparison_files
test_case 'headless helpers and URL encoding' headless_helpers
test_case 'public IP queries require explicit consent' explicit_network_query
test_case 'terminal and port helpers preserve command failures' terminal_and_ports
test_case 'directory helpers validate input and handle spaced names' directory_search_helpers
test_case 'service diagnostics bound logs and report unavailable units' service_diagnostics
test_case 'application network diagnostics validate targets and preserve failures' application_network_diagnostics
test_case 'compiler diagnostics report resolutions and failed version queries' compiler_diagnostics
test_case 'ELF diagnostics never execute the inspected file' elf_diagnostics
test_case 'build metadata is detected without execution' build_metadata
test_case 'build logs stream output and preserve arguments, status and shell options' build_logging
test_case 'build logging rejects unsafe paths and propagates log failures' build_logging_failures
test_case 'cgroup v2 resources include visible parent limits and namespaces' build_resources_v2
test_case 'cgroup v1 resources include mount roots and large unlimited limits' build_resources_v1
test_case 'malformed and unreadable resource constraints are explicit errors' build_resource_errors
test_case 'job budgets respect CPU and memory bounds without OpenMP overrides' build_job_budgets
test_case 'package ownership supports distro backends and literal paths' package_ownership
test_case 'container diagnostics require runtime selection and bound output' container_diagnostics
test_case 'archives with spaces extract without overwriting' extract_spaces
test_case 'disk reporting and configuration validation' disk_report
test_case 'service aliases and missing/failed states' service_report
test_case 'unavailable service manager is explicit' missing_service_manager
test_case 'cached package queries preserve errors and avoid refreshes' cached_updates
if command -v vim >/dev/null 2>&1; then
    test_case 'Vim works without plugins and reloads' vim_baseline
else
    SKIPPED=$((SKIPPED + 1))
    printf 'SKIP Vim not installed\n' | tee -a "$LOG"
fi
if [ -n "$ZSH_BIN" ]; then
    test_case 'Zsh prompt renders status, Git, venv and existing hook' zsh_prompt
    test_case 'Zsh startup and shared helpers' zsh_baseline
else
    SKIPPED=$((SKIPPED + 1))
    printf 'SKIP Zsh not installed\n' | tee -a "$LOG"
fi
printf '%s SUMMARY passed=%s failed=%s skipped=%s\n' "$(date -u +%FT%TZ)" "$PASSED" "$FAILED" "$SKIPPED" >>"$LOG"
printf '\nPassed: %s; failed: %s; skipped: %s\nLog: %s\n' "$PASSED" "$FAILED" "$SKIPPED" "$LOG"
[ "$FAILED" -eq 0 ]
