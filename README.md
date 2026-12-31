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

### Prompt

Bash and Zsh use a two-line prompt, leaving the input line as just `> `:

```text
23:42:18 nick@server ~/projects/app venv:app-env git:main * ? ahead:2 exit:1
>
```

The first line shows local time, user, host and current directory. `ROOT` warns
of effective root privileges, `SSH` marks an SSH session, and `exit:N` appears
only after a nonzero command exit. An active Python virtual environment appears
as `venv:NAME`; shell startup sets `VIRTUAL_ENV_DISABLE_PROMPT=1` to avoid a
duplicate prefix from Python's activation script.

Inside a Git worktree, the prompt shows the branch or detached commit, `*` for
staged/unstaged changes, `?` for untracked files and nonzero `ahead:N`/`behind:N`
counts. Counts compare with the locally stored upstream state; the prompt never
fetches. Git is optional; status uses porcelain v2 (Git 2.11+) and an unsupported
or failed status query displays `git:unavailable`. Git status may be slow in
large worktrees; filesystem monitor hooks are disabled for the prompt query.
No Powerline, network query or package is required.

Long paths and context fields are shortened where practical for narrow terminals.
Non-printable and non-ASCII bytes in dynamic prompt fields are displayed as `?`
to keep untrusted names from issuing terminal control sequences. Colour is
disabled by `NO_COLOR` or `TERM=dumb`. Existing Bash `PROMPT_COMMAND` hooks and
Zsh `precmd_functions` remain in place; `.bashrc.local` and `.zshrc.local` can
still override the prompt. As with other hooks, an existing Zsh `precmd` function
that changes `$?` before the hook array runs can affect the reported status.

Do not put credentials in the checkout. Generated editor/session state and local
override files are ignored. Removing old tracked state does not erase Git history.
Audit logs cover installation and tests, not general interactive commands or shell
history. Explicit `buildrun` invocations additionally create private build logs.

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
| `svcdiag UNIT [LINES]` | systemd unit details and recent warnings/errors; default 50 journal entries |
| `portwho PORT` | Listening TCP/UDP sockets and visible process ownership for one port |
| `httpcheck URL` | HTTP status, redirects and connection/total timing, using `curl` |
| `toolchain` | Available compiler/build-tool versions and all shell PATH resolutions |
| `buildinfo [DIRECTORY]` | Recognised build metadata filenames; never executes project code |
| `buildjobs [MIB_PER_JOB]` | Parallel-job estimate from CPU availability and memory headroom; default 1024 MiB/job |
| `buildrun COMMAND [ARGUMENT ...]` | Explicit command execution with live output, private logs, elapsed time and exit status |
| `elfinfo FILE` | Binary architecture, interpreter, required libraries and RPATH/RUNPATH; uses `file` and GNU `readelf` |
| `pkgowner FILE` | Installed package ownership using `dpkg-query`, `rpm` or `pacman` |
| `cps` | Docker/Podman containers, images, status/health and published ports |
| `cstats [CONTAINER]` | One CPU, memory and I/O snapshot; no continuous stream |
| `clogs [--follow] CONTAINER [LINES]` | Timestamped container logs; default 200 lines, follow only when requested |
| `cinfo CONTAINER` | Selected state, image ID, restart/OOM and resource-limit fields; no environment or command arguments |
| `cusage` | Read-only container/image/volume storage summary; never prunes |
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

### Application, build and container helpers

```bash
svcdiag nginx.service 100
portwho 443
httpcheck https://example.com/health
toolchain
buildinfo .
jobs=$(buildjobs 2048) && buildrun make -j"$jobs"
elfinfo /usr/bin/ls
pkgowner /usr/bin/ls
DOTFILES_CONTAINER_RUNTIME=podman cps
DOTFILES_CONTAINER_RUNTIME=podman cstats my-application
DOTFILES_CONTAINER_RUNTIME=docker clogs my-application 100
DOTFILES_CONTAINER_RUNTIME=podman cinfo my-application
DOTFILES_CONTAINER_RUNTIME=podman cusage
```

The diagnostic helpers are read-only: no service restarts, package refreshes,
image pulls, container execution or automatic `sudo`. **`buildrun` is the explicit
execution exception**: it runs exactly the command and arguments you supply, as
your current user. Missing tools, denied permissions and
unreachable runtimes are errors, never silently replaced with another backend.
`portwho` can only show process details available to your current account.

`svcdiag` needs a running systemd manager and `journalctl`. It accepts one literal
unit name, not a wildcard, and prints up to 1,000 warning-or-higher entries from
the last 24 hours. An inactive/failed service can still produce a successful
diagnostic report; this is not a service-health assertion.

`httpcheck` requires curl 7.29+ and accepts HTTP/HTTPS only, including redirects.
It follows at most five redirects, allows five seconds to connect and 15 seconds
overall, discards the response body and retains TLS certificate verification.
It ignores `.curlrc` so implicit configuration cannot change those limits.
HTTP 4xx/5xx and transport failures retain curl's nonzero exit status. Network
access occurs only when explicitly invoked.

`toolchain` runs version commands for trusted programs found in your PATH, not
build commands. It disables Go and Rustup automatic toolchain downloads for these
queries; custom compiler shims may still consult their own configuration.
It reports multiple PATH resolutions and returns nonzero if an available tool's
version query fails.

`buildinfo` checks only the selected directory for Make, CMake, Meson, Ninja,
Autotools, SCons, Bazel, Cargo, Go, Maven, Gradle, Node and Python project files.
It does not parse their contents, recurse, infer a safe build command or run
configure scripts. No recognised files is an explicit nonzero result.

`buildjobs` uses GNU `nproc` (ignoring OpenMP overrides) and Linux procfs. It
intersects current CPU affinity with visible cgroup v1/v2 CPU quotas, rounded down
but never below one CPU. It takes the smallest of host `MemAvailable` and each
visible ancestor's memory-limit headroom (`limit - current usage`). Older kernels
without `MemAvailable` use `MemFree`. It handles separate controller mounts,
mount roots, unlimited values and parent limits; malformed/unreadable constraints
are errors. The MiB/job argument accepts 1-999999. The result is at least one,
with a warning if even one job exceeds the memory budget. This is a conservative
snapshot/estimate, **not an OOM guarantee**: project requirements vary, resource
usage changes, and limits hidden outside a cgroup namespace cannot be inspected.
Use `jobs=$(buildjobs) && buildrun make -j"$jobs"` so estimation errors prevent
an unintended unrestricted build.

`buildrun` uses the baseline GNU coreutils tools (`tee`, `mktemp`, `date`, `stat`,
`mkdir`). Each invocation creates a distinct mode-600 log under
`${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/builds/`; both the `dotfiles` and
`builds` directories must be owned by you, mode 700 and not symlinks. The state
location must be absolute. No existing directory's permissions are changed.
Combined stdout/stderr is streamed live and logged, with UTC start/end records
and elapsed seconds. Arguments are passed without `eval`; the header records
only the command name, not its arguments. **Build output can still contain
secrets; logs are not redacted or automatically expired.**
The command's nonzero exit status is retained, including 127 for a missing
command. Logging failures are explicit and make an otherwise successful run fail.
Caller options, umask and working directory are unchanged. This is not a sandbox
or process supervisor; forced interruption may leave an incomplete log.

`elfinfo` needs `file` 5+ and GNU binutils 2.23+; it reads metadata without `ldd`,
loading target libraries or executing the inspected file.
`pkgowner` uses GNU `realpath` without following symlinks, preserves literal
filename characters and can query paths whose files have been removed.
Auto-detection prefers `dpkg-query`, then `rpm`, then `pacman`; the existing
`DOTFILES_PACKAGE_MANAGER` override also applies (`rpm` is additionally accepted
by `pkgowner`, while update queries use `dnf`, `yum` or `zypper`).

Container helpers require Docker 20.10+ or Podman 3.4+. If both commands exist,
set `DOTFILES_CONTAINER_RUNTIME=docker` or `podman`; otherwise the available
runtime is selected automatically. Existing contexts/connections are honoured,
never changed. Rootless Podman works without access to a privileged Docker socket;
do not grant additional socket permissions just to use these helpers.
`clogs` accepts 1-10,000 trailing lines; `--follow` explicitly enables streaming
beyond that initial tail. Reports and logs go to the terminal, not automatic
audit files, and application logs may contain sensitive information.
`cinfo` uses container-only inspection and a fixed field allowlist, excluding
environment, command arguments, labels, mounts and full inspection JSON. Resource
values retain Docker/Podman units and defaults: memory is bytes, NanoCPUs are
billionths of a CPU, and quota/period are microseconds; zero/negative/default
values have runtime-specific meanings. It reports configuration, not effective
limits imposed by parent cgroups. `cusage` runs `system df` without verbose
per-object listings or any deletion/prune operation; shared-layer and reclaimable
space figures are runtime estimates, not guaranteed recoverable disk space.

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
