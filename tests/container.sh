#!/usr/bin/env bash
# =============================================================================
# container.sh | v1.0.1 | Nick Southorn | 2026-12-30
# =============================================================================
# Purpose      : Prepare a disposable CI container and drop privileges for tests
# Requires     : Bash 4.2+, root inside a dedicated container, package networking
# Usage        : bash /src/tests/container.sh (CI only)
# Example      : See .github/workflows/ci.yml for the docker run command
#
# Changes:
#   v1.0.1 - 2026-12-30 - Install comparison tools and replace minimal coreutils
#   v1.0.0 - 2026-12-30 - Initial release
# =============================================================================
set -euo pipefail
if [ ! -f /.dockerenv ] || [ ! -d /src/tests ] || [ "$EUID" -ne 0 ]; then
    printf 'This helper is only for the disposable CI Docker container.\n' >&2
    exit 1
fi
case ${RESULT_NAME-} in debian | ubuntu | rocky | opensuse | arch) ;;
*)
    printf 'Invalid result name\n' >&2
    exit 2
    ;;
esac
if ! [[ ${TEST_UID-} =~ ^[0-9]+$ ]] || [ "$TEST_UID" -eq 0 ]; then
    printf 'TEST_UID must be a nonzero numeric user ID\n' >&2
    exit 2
fi
if command -v apt-get >/dev/null; then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq bash coreutils diffutils findutils util-linux \
        passwd grep sed gawk tar gzip git vim zsh
elif command -v dnf >/dev/null; then
    # Minimal Rocky images include coreutils-single, which conflicts with coreutils.
    dnf install -y -q --allowerasing bash coreutils diffutils findutils util-linux shadow-utils grep sed gawk tar gzip git vim-enhanced zsh
elif command -v zypper >/dev/null; then
    zypper --non-interactive install bash coreutils diffutils findutils util-linux shadow grep sed gawk tar gzip git vim zsh
elif command -v pacman >/dev/null; then
    pacman -Syu --noconfirm bash coreutils diffutils findutils util-linux shadow grep sed gawk tar gzip git vim zsh
else
    printf 'Unsupported CI distribution\n' >&2
    exit 3
fi
if getent passwd "$TEST_UID" >/dev/null; then
    user=$(getent passwd "$TEST_UID" | cut -d: -f1)
else
    useradd --create-home --uid "$TEST_UID" dotfiles-test
    user=dotfiles-test
fi
chown "$TEST_UID" /results
runuser -u "$user" -- bash /src/tests/run.sh --log "/results/$RESULT_NAME.log"
