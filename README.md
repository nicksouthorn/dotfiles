# Portable Linux dotfiles

A familiar Bash environment with optional Vim, Zsh and desktop configurations.
Installation runs as your normal user, works from any checkout location and does
not download plugins, install packages, change your login shell or use `sudo`.

## Quick start

Keep the checkout somewhere permanent: shell configurations are symlinks into it.
From your cloned checkout:

```bash
bash install.sh doctor
bash install.sh --dry-run
bash install.sh
```

Existing conflicting files are **not overwritten**. Review the dry run, then use
`--replace` to move originals into private backups before installing:

```bash
bash install.sh --profile core,development --replace --dry-run
bash install.sh --profile core,development --replace
bash install.sh status --profile core,development
```

Open a new terminal afterwards. To reload just the interactive Bash settings:

```bash
. "$HOME/.bashrc"
```

Installation can be partial if a destination conflicts or an operation fails.
The exit status is nonzero, diagnostics identify the problem and the printed
restore ID identifies changes already made. A second identical installation is
idempotent and creates no new backup run.

## Requirements and portability

- Linux and Bash **4.2+**. Debian/Ubuntu, RHEL derivatives, SUSE/openSUSE and Arch
  are the target families. BSD/macOS and non-Bash installer execution are not
  supported.
- GNU coreutils **8.22+**, findutils **4.5+**, util-linux **2.23+** (`flock`),
  diffutils **3.3+** (`cmp`), `grep` **2.20+**, `sed` **4.2+** and a POSIX-compatible `awk`.
  These baseline tools normally accompany a Linux installation.
- An existing home directory owned by the installing user. Root installation is
  refused; do not run the installer with `sudo`.
- Optional: Vim **8+** with normal features (not a tiny build), Zsh **5+**,
  Git **2+**, bash-completion **2+**.
  Other helper dependencies are checked when the helper is invoked.

`doctor` reports missing tools without installing anything. For minimal machines,
the corresponding base package groups are typically:

| Family | Base packages |
| --- | --- |
| Debian/Ubuntu | `bash coreutils diffutils findutils util-linux grep sed mawk` |
| RHEL/Rocky/Alma/Fedora | `bash coreutils diffutils findutils util-linux grep sed gawk` |
| SUSE/openSUSE | `bash coreutils diffutils findutils util-linux grep sed gawk` |
| Arch | `bash coreutils diffutils findutils util-linux grep sed gawk` |

Use your administrator's normal package process. A systemd installation is not
required for shell setup; only the service-reporting helper requires a running
systemd manager.

## Profiles

Profiles are comma-separated; every selection includes `core`.

| Profile | Contents |
| --- | --- |
| `core` (default) | Bash login/interactive settings, aliases, shared functions, offline Git completion, disk/service utilities and monitor settings |
| `development` | A functional, plugin-free Vim baseline |
| `zsh` | Zsh settings using the same environment, aliases and helpers |
| `desktop` | Optional Openbox/LXDE, Picom/legacy Compton, Termite, htop, Fastfetch/legacy Neofetch and modern Conky settings; desktop launcher |
| `mail` | Inactive Mutt example only; never installs an active mail account |

```bash
bash install.sh --profile development,zsh
bash install.sh --profile desktop --dry-run
```

The manifests in [profiles](profiles/) distinguish:

- `link`: settings shared with the checkout; pulling changes affects these files.
- `copy`: mutable application settings, seeded once. Existing settings are kept,
  even when they differ; explicitly use `--replace` to reseed them with a backup.
- `exec`: utilities copied with executable permissions into `~/.local/bin`.
  Rerun installation after updating their source.

The installer creates missing parent directories and refuses symlinked destination
parents. It never writes outside the selected home. An explicit target is useful
for inspection or a separate home owned by you:

```bash
bash install.sh --target "$HOME/test-home" --dry-run
```

The target must already exist. `XDG_CONFIG_HOME` and `XDG_STATE_HOME` are honoured
only when they are inside that target; relative paths and traversal are rejected.
When testing another target, unset inherited values pointing at your normal home:

```bash
env -u XDG_CONFIG_HOME -u XDG_STATE_HOME \
    bash install.sh --target "$HOME/test-home" --dry-run
```

## Backups, restore and audit logs

Default state location: `~/.local/state/dotfiles`, or
`$XDG_STATE_HOME/dotfiles` when configured.

- `install.log`: UTC timestamp, PID, UID, operation and destination.
  Rotates to `install.log.1` after 5 MiB at the start of the next operation.
- `runs/ID/manifest.tsv`: per-file change journal.
- `runs/ID/backup/`: original files, directories or symlinks moved aside.
- Completion markers support interrupted installation/restore recovery.

State directories are mode `700`; journals and logs are mode `600`. A lock
serialises mutations. Logging failures stop the affected operation; unsuccessful
operations are not reported as successful.

```bash
bash install.sh restore 20261230T120000-000001 --dry-run
bash install.sh restore 20261230T120000-000001
bash install.sh uninstall --dry-run
bash install.sh uninstall
```

Use the actual ID printed by your installation. Restore works in reverse order;
uninstall restores all recorded runs, newest first. Files changed after installation
are preserved and reported as conflicts, not silently deleted. Resolve a conflict
by moving your edited object somewhere safe before retrying. Do not edit journals
or remove backups needed by an incomplete restore.

The journal handles process interruptions; it is not a power-loss-proof filesystem
transaction. Recovery logs/history and newly created empty parent directories are
retained after uninstall. Back up the state directory separately if required.
`--dry-run`, `status`, `doctor` and help do not create logs or install files.
Exit codes: `0` success, `1` incomplete operation, `2` invalid arguments,
`3` unsupported platform/runtime or missing installer dependency.

## Personal settings and startup

- `~/.bash_profile` retains an existing `~/.profile`.
- Noninteractive Bash returns immediately from `~/.bashrc`.
- Existing `~/bin` and `~/.local/bin` are prepended once; existing PATH ordering is
  otherwise preserved.
- No package update checks, downloads or public-IP queries run during startup.
- `NO_COLOR` or `TERM=dumb` selects plain output/prompts.
- Standard `cp`, `df` and `diff` retain their meanings. Optional enhanced commands
  are `cprogress`, `cdf` and `cdiff`; Git aliases respect the current upstream.
- Local overrides: `~/.bashrc.local`, `~/.zshrc.local`, `~/.vimrc.local` and
  `$XDG_CONFIG_HOME/dotfiles/env.local`.
- Zsh uses native completion/history and rejects insecure completion directories.
  Installing its profile does not run `chsh`.

Do not put credentials in the checkout. Generated editor/session state and local
override files are ignored. Removing old tracked state does not erase Git history.
Audit logs cover installation and tests, not interactive commands or shell history.

## Functions and utilities

Shared function definitions are in [shell/functions.sh](shell/functions.sh);
`bin/bash_functions` remains a compatibility loader.

| Helper | Behaviour / optional dependency |
| --- | --- |
| `path`, `npath`, `libpath` | One path entry per line |
| `printHr`, `wpoxiy TOTAL PART` | Terminal rule; validated percentage calculation |
| `genRandomText COUNT` | Uppercase sample text; **not for secrets** |
| `genPasswd BYTES` | OpenSSL random bytes encoded as base64; byte count is not output length |
| `lbkp FILE` | Unique sibling backup; quotes spaces and leading hyphens |
| `commShowSimilar A B [NEW_FILE]` | Sorted intersection; refuses an existing output file |
| `findAndSum [DIR]` | Allocated usage in KiB using `du`, not summed apparent sizes |
| `dirsize DIRECTORY` | Human-readable directory size using `du` |
| `fd NAME_PATTERN`, `ff NAME_PATTERN` | Case-insensitive directory/file search below the current directory; accepts filename globs |
| `cls` | Clear the screen and scrollback using `clear` and a terminal escape sequence |
| `ports` | Numeric listening TCP/UDP sockets using `ss` (iproute2) |
| `showBlk`, `showGroups [USER]` | `lsblk`; group membership |
| `showIPS [--public]` | Local `ip` addresses; explicit `--public` uses HTTPS via `curl` |
| `myip` | External IP only, using the same explicit HTTPS lookup; no local `ip` dependency |
| `ddg WORDS...` | Encoded search URL; launches `xdg-open` only in a graphical session |
| `extract [-C DIR] ARCHIVE...` | New output directory per archive; preserves original archives |
| `monitorSize` | X11 `xrandr`; explicit error for headless/Wayland sessions |
| `showUp`, `showNUp` | Candidate updates from local package metadata; preserves query failures |
| `psg PATTERN`, `topTen` | `pgrep` process search; first-word shell-history summary |
| `docs`, `dots`, `mus`, `pics` | Personal-directory navigation; `DOTFILES_DIR` overrides `dots` |

Extraction checks for the appropriate `tar`, `unzip`, `gzip`, `bzip2`, `xz`,
`unrar`, `7z`, `cabextract` or `uncompress`. **Only extract trusted archives**:
separate directories are not an archive sandbox or a traversal guarantee.
`topTen` is a convenience summary, not a parser for compound/multiline commands.

Update queries support APT, DNF/Yum, Zypper and Pacman, in that detection order.
They never elevate privileges or refresh metadata; cached information can be stale.
Set `DOTFILES_PACKAGE_MANAGER=apt|dnf|yum|zypper|pacman` to override auto-detection.
A broken cache is an error, not a count of zero.

Installed `diskSpace [MOUNTPOINT ...]` and `systemStatus` read
`$XDG_CONFIG_HOME/dotfiles/monitor.conf`. This is validated `key=value` data, never
sourced shell code. `showServices` is a compatibility entry point for `systemStatus`.
Edit repeated `mountpoint=` and `service=Label|unit,alternative-unit` entries for
your machine. Missing units, inactive units and failed queries are distinguished.
Piped output contains no ANSI escapes.

## Optional applications

Vim starts without plugins or an Internet connection. The optional original plugin
list and native-package guidance are in
[examples/vim-plugins.txt](examples/vim-plugins.txt). Pin reviewed plugin revisions
manually; there are no automatic plugin updates or mandatory icon fonts.
Use `sudoedit`, not an editor mapping that shells out to privileged `tee`.

The desktop profile is opt-in and does not start applications or alter your session.
Picom and legacy Compton have separate settings; do not run both compositors.
Termite and Neofetch are legacy options; prefer a maintained terminal and Fastfetch.
Conky uses Lua configuration for 1.10+ and the default-route interface rather than a
machine-specific wireless name. `examples/conky-legacy.conf` is archival only.

Openbox/LXDE's `lxde-rc.xml` is a seed, not a universal desktop configuration:
standalone Openbox users should adapt it as `rc.xml`; some bindings still require
LXPanel/LXDE. `dotfiles-desktop terminal|files|run|screenshot|displays` detects known
applications and reports unavailable actions. Wayland display management is left
to the compositor. Review application-version-specific settings before enabling
an optional desktop component.

The Mutt example requires local paths, account settings and a private credential
manager. Its placeholder identities are not a working account; never commit mail
passwords or activate the example unchanged.

## Tests and CI

Run as an ordinary Linux user:

```bash
bash tests/run.sh
bash tests/run.sh --log /tmp/dotfiles-regression.log
bash tests/check.sh
```

The regression runner isolates every case with a disposable HOME and command mocks;
it never installs into your real home, updates packages or launches desktop apps.
It prints results and keeps a private UTC log, by default under
`$XDG_STATE_HOME/dotfiles/tests/`. Explicit log paths must not already exist.
Vim and Zsh runtime cases are skipped with a clear message if unavailable.

Static checks require ShellCheck **0.9+**, shfmt **3+** and Zsh **5+**.
Optional configuration parsers: `xmllint`, Lua **5.4** (`luac`) and Node.js **18+**.
CI also validates configurations and runs rootless regression tests inside
Debian, Ubuntu, Rocky Linux, openSUSE and Arch containers, uploading result logs.
Its package-bootstrap helper is restricted to dedicated Docker containers;
do not run it directly on a host.

Local verification uses Ubuntu under WSL, Bash, Zsh and Vim. Distribution-matrix
results are available in [GitHub Actions](https://github.com/nicksouthorn/dotfiles/actions/workflows/ci.yml);
they are separate from local coverage. Graphical sessions, mail accounts and every
optional application version are not end-to-end tested by this framework.
