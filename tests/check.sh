#!/usr/bin/env bash
# =============================================================================
# check.sh | v1.0.0 | Nick Southorn | 2026-12-30
# =============================================================================
# Purpose      : Validate authored shell, XML, Lua and JSON configuration
# Requires     : Bash 4.2+, ShellCheck 0.9+, shfmt 3+, Zsh 5+ and optional parsers
# Usage        : bash tests/check.sh
# Example      : bash tests/check.sh
#
# Changes:
#   v1.0.0 - 2026-12-30 - Initial release
# =============================================================================
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
files=(install.sh .bashrc .bash_profile .bash_aliases shell/env.sh
    shell/functions.sh bin/bash_functions bin/diskSpace.sh bin/systemStatus.sh
    bin/desktop.sh showServices.sh lib/monitor.sh tests/run.sh tests/check.sh
    tests/container.sh)
for file in "${files[@]}"; do
    bash -n "$file"
    if LC_ALL=C grep -q $'\r' "$file"; then
        printf 'CRLF is not permitted: %s\n' "$file" >&2
        exit 1
    fi
done
shellcheck --norc -x "${files[@]}"
shfmt -d -i 4 -ci "${files[@]}"
for file in .zshrc shell/functions.sh shell/env.sh .bash_aliases; do
    zsh -n "$file"
done
if command -v xmllint >/dev/null; then
    xmllint --noout .config/openbox/lxde-rc.xml .config/openbox/menu.xml
else printf 'SKIP xmllint unavailable\n'; fi
if command -v luac >/dev/null; then
    luac -p .config/conky/conky.conf
elif command -v luac5.4 >/dev/null; then
    luac5.4 -p .config/conky/conky.conf
else printf 'SKIP Lua parser unavailable\n'; fi
# A JSON parser is not required by the runtime. CI can validate JSONC with Node.
if command -v node >/dev/null; then
    node -e 'const fs=require("fs"); const text=fs.readFileSync(".config/fastfetch/config.jsonc","utf8"); JSON.parse(text.replace(/^\/\/.*$/gm,""));'
else printf 'SKIP JSON parser unavailable\n'; fi
