<!--
// -------------------------------------------------------------
//
//!\file INSTALL.md
//!\brief Makeshift2 installation and project setup
//!\author Colin J.D. Stewart
//
// -------------------------------------------------------------
//
//           Copyright (c) 2026. Colin J.D. Stewart.
//                   All rights reserved
//
// -------------------------------------------------------------
-->

# Installing Makeshift2

Run the same standalone script to install Makeshift2 or update an existing installation. The installed command supports `init`, `+dep`, `-dep`, `update`, `--version` and `--help`. Run `makeshift deps` to prepare dependencies separately from a build.

## Install the command

Use a POSIX shell with Git. On Windows, use Git Bash or MSYS2. Building a project also requires GNU Make and the project's compiler toolchain.

### Install from a local clone

Run the script in the Makeshift2 checkout. You can also invoke it by path from another directory.

```sh
./install.sh
```

The installer detects the checkout beside the script and copies the current build files, tools, README and licence into `$MAKESHIFT_HOME/makeshift2`. It includes uncommitted edits and new, non-ignored files in the runtime directories. Git history, tests and local configuration stay in the source checkout. This works offline and takes precedence over `MAKESHIFT_REPOSITORY`.

The copy is independent. Run `makeshift update` to refresh it from the original checkout. For a live link on Linux or macOS, see [Develop Makeshift2 locally](#develop-makeshift2-locally).

### Install from a standalone download

Save [install.sh](../install.sh) separately from the checkout. The standalone script clones `ssh://git@git.local/colin/makeshift2.git` by default, so you need SSH access to that host. To use a trusted mirror, set `MAKESHIFT_REPOSITORY` to its clone URL before installing. The installer records the origin for future updates.

```sh
sh install.sh
```

### Choose the installation directory

The installer asks where to keep the checkout, command and cache. For example, in Git Bash you might see

```text
Makeshift home directory [C:/Users/Colin/.makeshift]:
```

Press **Enter** to accept the path in brackets, or type an absolute directory path and press **Enter**. The suggested path is `$HOME/.makeshift` unless you have already set `MAKESHIFT_HOME`. Choosing `D:/Development/.makeshift` clones the repository into `D:/Development/.makeshift/makeshift2`.

The default layout includes optional configuration and cache directories for future dependency management.

```text
~/.makeshift/
├── bin/makeshift      Shell launcher
├── bin/makeshift.cmd  PowerShell and Command Prompt launcher (Windows only)
├── makeshift2/        Local copy or Git checkout
├── config             Optional user settings
└── cache/
    ├── repositories/  Shared Git objects
    └── checkouts/     Source trees by revision
```

### Register the command on PATH

The installer asks before changing your user PATH. Press **Enter** or type `y` to accept, or type `n` to leave your settings unchanged. The launchers are installed either way.

- **Linux and macOS** — The prompt names the startup file. The installer uses `.zshrc` for Zsh, `.bashrc` for Bash on Linux, and the first existing Bash login file on macOS (defaulting to `.bash_profile`). For sh, dash and ksh it uses `.profile`. It skips linked files and leaves existing Makeshift2 settings intact. If you move your installation, edit the existing `MAKESHIFT_HOME` line. For other shells, configure PATH manually.
- **Windows** — The installer uses Windows PowerShell to add the selected `bin` directory to your Windows user PATH. It leaves the system PATH unchanged. The `makeshift.cmd` wrapper uses the Bash and Git locations found during installation. Keep Git Bash or MSYS2 installed and rerun the installer if you move it.

Restart your terminal after accepting. In PowerShell or Command Prompt, run

```text
where.exe makeshift.cmd
makeshift --version
```

If you declined registration, you can add the installation's `bin` directory to **Path** under **Environment Variables → User variables** in Windows.

To use the command immediately in the current POSIX shell, apply the lines printed by the installer. For the default location, use

```sh
export MAKESHIFT_HOME="$HOME/.makeshift"
export PATH="$MAKESHIFT_HOME/bin:$PATH"
```

Run `command -v makeshift` to check which command your shell will use. Run `makeshift --version` to see the installed Git revision.

### Unattended installation

When standard input is not a terminal, the installer uses the suggested directory and skips PATH registration. To choose a location in CI, set `MAKESHIFT_HOME` first.

```sh
export MAKESHIFT_HOME="$HOME/tools/.makeshift"
sh install.sh </dev/null
export PATH="$MAKESHIFT_HOME/bin:$PATH"
```

## Manual installation

Use these steps to install from Git without running `install.sh`. Start with a new installation directory. If you already have a checkout there, follow [Update Makeshift2](#update-makeshift2) instead.

### 1. Choose a directory and clone Makeshift2

Run the following commands in the same shell. For a custom location, change the first line. In Git Bash, use a shell path such as `/d/Development/.makeshift`. Set `MAKESHIFT_REPOSITORY` first if you use a trusted mirror.

```sh
export MAKESHIFT_HOME="$HOME/.makeshift"
mkdir -p "$MAKESHIFT_HOME/bin"
git clone "${MAKESHIFT_REPOSITORY:-ssh://git@git.local/colin/makeshift2.git}" "$MAKESHIFT_HOME/makeshift2"
```

### 2. Install the launcher

Copy the launcher into your user command directory. If prompted to overwrite an existing command, check that it belongs to this Makeshift2 installation before agreeing.

```sh
cp -ip "$MAKESHIFT_HOME/makeshift2/tools/makeshift.sh" "$MAKESHIFT_HOME/bin/makeshift"
```

This manual procedure installs the POSIX shell command. On Windows, run the [installer](#install-the-command) against the same directory to generate the native command wrapper for PowerShell and Command Prompt.

### 3. Add the command to your shell and verify it

```sh
export PATH="$MAKESHIFT_HOME/bin:$PATH"
command -v makeshift
makeshift --version
```

The first check should show the launcher you just copied. The second prints `Makeshift2` and the short Git revision. Add both `export` lines from steps 1 and 3 to your shell startup file in that order to keep the settings for future sessions.

## Update Makeshift2

Run the following from any directory to update the installation selected by your PATH.

```sh
makeshift update
makeshift --version
```

The command skips the installation and PATH prompts. It leaves project dependencies and lock files alone. If your launcher predates this command, rerun the original installer once and choose the existing installation directory.

- **Local copy** — Refreshes the installed files from the original checkout, including uncommitted changes, without network access. The installer records the checkout path in `.makeshift-source`. If you move the checkout, rerun its installer from the new location. Changes made directly to the installed copy block updates.
- **Git installation** — Checks the working tree, origin and upstream branch, then runs a fast-forward-only pull. Resolve any local edits or diverging history before retrying. For a manually cloned mirror, set `MAKESHIFT_REPOSITORY` to the expected origin URL before running the command.
- **Development link** — Refreshes the launcher. Source changes are already live, so the command leaves the working tree alone.

For a manual Git update, check that `git status --short` prints nothing before pulling.

```sh
git -C "$MAKESHIFT_HOME/makeshift2" status --short
```

If the checkout is clean, run

```sh
git -C "$MAKESHIFT_HOME/makeshift2" pull --ff-only
```

After a successful pull, repeat [step 2](#2-install-the-launcher) to refresh the launcher and run `makeshift --version` to verify the update.

## Initialise a project

Run `makeshift init` in the project root. For example, inside a directory named `fracture-formats` you can accept these defaults by pressing Enter at each prompt.

```text
Project name [fracture-formats]:
Dependency directory [dep]:
Create a makefile? [Y/n]:
```

Use `makeshift init --yes` to accept the defaults without prompts. Non-interactive runs also use the defaults. Names start with a letter or digit and may contain letters, digits, dots, underscores and hyphens. Choose a single dependency directory name such as `dep` or `vendor`.

With the default installation, the generated `.deps` contains

```ini
@destination = dep/

makeshift2 = path:~/.makeshift/makeshift2
```

The generated `makefile` includes the following project settings plus a check that can restore the framework link

```makefile
PROJECT := fracture-formats

include dep/makeshift2/makeshift.mk
```

The command creates a symbolic link on Linux and macOS or a junction on Windows. It records newly created
links in `build/deps/links.state`. An existing link to the same installation can be reused without taking
ownership. Conflicting files and links stop initialisation.

The command keeps existing makefiles and appends missing rules for `/dep/`, `/build/`, `/src/bld/`,
`/packages/*/src/bld/`, `/.deps.local`, `.fdsync/` and `.fdsync-init-*/` to `.gitignore`.
The FDSync rules cover workspace and temporary initialisation directories at any depth.
You can still commit `.fdsyncignore` to share synchronisation rules.
A custom dependency directory replaces `dep` in the generated paths. You can rerun `makeshift init` with the generated manifest to restore the link. Additional
dependency declarations are preserved. Initialisation stops if the manifest is invalid or its Makeshift2 entry
conflicts with the installation.

Review the makefile, `.deps` and `.gitignore` before committing. A custom installation outside your home directory produces an absolute path in `.deps`, which may differ on other machines. The makefile includes the framework immediately. Follow the [build guide](BUILD.md) to configure libraries, executables and packages.

## Edit dependencies

Run these commands from the directory containing `.deps`. Use `makeshift +dep` or `makeshift deps add` to enter a name, choose a local directory, Git repository or both, and specify a destination and optional status. For a Git source, choose the remote default branch, a branch, a tag or a full commit ID.

When you select **Git repository with local checkout**, Makeshift reads the checkout's `origin` URL and skips the URL prompt. If the checkout or origin is missing, enter the URL manually. Select **Local directory** to store just the path.

On the command line, `--path` detects an origin automatically. An explicit `--git URL` takes precedence. Use `--path DIR --local` to skip detection. Detection reads local Git configuration without contacting the remote. Embedded HTTP credentials are rejected.

```sh
makeshift +dep shocktest --path ../shocktest
makeshift +dep glfw --git https://github.com/glfw/glfw.git --tag 3.4
makeshift deps add formats --git ssh://git@example.org/formats.git --branch main --path ../formats
```

Relative paths are relative to the manifest. `--destination` sets the complete link path for one dependency. Use `--optional` for optional sources. Run `makeshift +dep --help` for all options. These commands validate and save declarations without cloning repositories or creating dependency links. Run `make` to prepare the new dependencies.

Use `makeshift -dep` or `makeshift deps remove` to select an entry by number. Press Enter at the confirmation prompt to cancel. Confirming removes the declaration, its matching `.deps.lock` record if present and any verified generated link. Removing the Makeshift2 entry itself can leave a makefile with a missing include.

For scripts, supply a name and use `--yes` to skip confirmation. Add `--clean` to request link cleanup.

```sh
makeshift -dep shocktest --yes
makeshift deps remove glfw --yes --clean
```

Only project-relative links matching the recorded type, destination and target can be cleaned. Unmanaged links, source directories and the shared cache are left alone. Review any corresponding personal override in `.deps.local` separately.

## Resolve dependencies

Run `make` as usual. When `.deps` exists, GNU Make runs the resolver before evaluating subsequent build rules, including parallel builds. Existing links and clean cached revisions are reused. The framework skips preparation for `make clean` and `make help`. A project without a manifest skips resolution entirely.

| Command | Behaviour |
| --- | --- |
| `make deps` | Prepare dependencies without building products |
| `makeshift deps` | Run the same resolver without GNU Make |
| `make DEPS_OFFLINE=1` or `makeshift deps --offline` | Use existing directories and cached objects only |
| `make DEPS_NO_LOCAL=1` or `makeshift deps --no-local` | Ignore personal source overrides |

Newly generated makefiles prefer a [vendored resolver](#build-without-an-installed-command) and otherwise call the installed `makeshift` command if the framework include is missing. For older makefiles with an unconditional include, run `makeshift deps` once if `dep/makeshift2` itself is missing. Existing makefiles are preserved.

### Sources and links

- A `path` entry links an existing directory. Relative paths start at the project root. Makeshift never creates an empty source to satisfy a missing dependency.
- A `git` entry with a `path` uses that checkout if its origin matches exactly. Existing working copies retain their branch, index and local edits. When the path is absent, Makeshift prepares the selected revision there.
- A `git` entry without a `path` uses a shared checkout under `$MAKESHIFT_HOME/cache`. Different revisions have separate directories. Do not edit these cached checkouts.
- `optional:true` allows unavailable sources to be skipped with a warning. A wrong origin, changed link, invalid declaration or damaged cache still stops preparation.

Makeshift records newly retrieved Git revisions in `.deps.lock`. Commit the lock for reproducible selection. Ordinary builds reuse compatible pins. An existing developer checkout can differ from a pin and is preserved with a warning.

## Frozen dependency resolution

Generate the lock with `makeshift deps lock` and commit it. For projects with only Git dependencies, use `makeshift deps --frozen` or `make DEPS_FROZEN=1`. Every active Git declaration, including an optional one, must have a matching lock entry. The resolver ignores `.deps.local`, refuses dirty or divergent checkouts and never writes the lock. It can fetch the pinned revision unless you also request offline mode.

Path-only dependencies have no remote revision to verify. This includes the local Makeshift2 installation created by `makeshift init`. To accept responsibility for provisioning **all** path-only sources, use `--allow-local` or `DEPS_ALLOW_LOCAL=1`. The resolver reports each exception. Git checks stay enabled.

For a project with a local Makeshift2 installation, prepare the sources once while connected. Subsequent builds can run offline.

```sh
makeshift deps lock
makeshift deps --frozen --allow-local
make DEPS_FROZEN=1 DEPS_ALLOW_LOCAL=1 DEPS_OFFLINE=1
```

`makeshift deps check --frozen --allow-local` validates the same pins without preparing missing links. To change pins, run `lock` or `update` separately without frozen mode.

## Recursive Git submodules

```sh
makeshift +dep engine --git https://example.org/engine.git --branch main --recursive
```

This illustrative command records `recursive:true`. A global `@recursive = true` applies to Git dependencies unless overridden with `recursive:false`. Changes to the policy require a matching lock entry. Use `makeshift deps lock` to reconcile it.

Makeshift initialises nested submodules at the exact commits recorded by their parents in newly prepared checkouts. Recursive and plain checkouts use separate cache directories even at the same parent revision. Prepare recursive checkouts online before using offline mode. If an existing developer checkout has missing or divergent submodules, inspect it and run `git submodule update --init --recursive` there when appropriate. Makeshift leaves that checkout untouched.

## Inspect the shared cache

Run these commands from any directory. They read the cache without contacting remotes, changing project state or deleting files.

```sh
makeshift deps cache list
makeshift deps cache verify
makeshift deps cache verify --cache /path/to/another/cache
```

Both commands default to `$MAKESHIFT_HOME/cache` or `~/.makeshift/cache`. Specify `--cache DIR` to inspect a separate manifest or dependency cache. The report lists each bare repository and checkout by path, with its type and status. Verification checks Git object integrity, origin identity, checkout revisions, working tree changes and recursive submodule state. An invalid entry produces a nonzero exit status. An absent cache is treated as empty.

## Maintain dependencies

| Shell command | GNU Make equivalent |
| --- | --- |
| `makeshift deps list` | `make deps-list` |
| `makeshift deps check` | `make deps-check` |
| `makeshift deps clean` | `make deps-clean` |
| `makeshift deps lock` | `make deps-lock` |
| `makeshift deps update` | `make deps-update` |
| `makeshift deps update shocktest` | `make deps-update DEP=shocktest` |

### Inspect without making changes

`list` and `check` use local information only. They leave the project, working trees and cache unchanged. They show status, the checkout revision, the selected pin, source path and link destination. Redirect output to a file for a tab-separated report. Inactive platform entries appear in `list` and are excluded from `check`.

`check` exits with a nonzero status for missing required dependencies, conflicting links, lock mismatches and dirty or divergent Git checkouts. Unavailable optional sources are reported as skipped. Use `makeshift deps` to restore missing links.

### Clean generated links

`clean` verifies every recorded link before removing any. If a link has been replaced, inspect it and the
corresponding entry in `build/deps/links.state`. The command leaves unmanaged links, sources, caches and
`.deps.lock` intact. External destinations must still be declared. Cleanup includes the framework link when
Makeshift created it. Run `makeshift deps` before using an older makefile that unconditionally includes that
link.

### Pin or update Git dependencies

`lock` uses the project's canonical manifest, ignoring personal path overrides. It resolves missing or changed selectors, keeps compatible pins and removes obsolete entries. It can fetch Git objects but does not publish links. Run `makeshift deps` afterwards to materialise newly pinned revisions.

`deps update` refreshes branch, tag and default-branch references and prepares the selected sources. Exact commit declarations stay pinned. Pass a name to limit the update to one active Git dependency. Developer working copies are left untouched even when a pin advances. Review any manual checkout instructions and commit the resulting `.deps.lock` changes. Use `makeshift update` separately to refresh the installed tool.

### Personal source overrides

To use a developer directory with a different origin, explicitly override its declared name in the untracked `.deps.local` file before the first resolution.

```ini
shocktest = path:../shocktest
```

This path-only override bypasses Git retrieval and origin checks for that dependency and leaves the shared lock unchanged. Only path overrides are supported. Conflicting existing links require manual review. Makeshift refuses to overwrite an unrelated file, directory or link.

## Develop Makeshift2 locally

On Linux and macOS, to use an existing working copy for the command itself, run the development installer from that checkout instead of cloning into `~/.makeshift/`.

```sh
./install.sh --dev
```

This links `$MAKESHIFT_HOME/makeshift2` to your working copy. Use the same `PATH` setup as above.

For a local copy installation, `makeshift update` refreshes the installed files from the original checkout. Existing project links continue to point to the installation.

## Build without an installed command

To distribute a project with its own resolver, start from a makefile generated by the current `makeshift init`. Run the following in the project root while you still have the installed CLI.

```sh
makeshift deps vendor
makeshift deps clean
```

The first command copies the standalone shell and AWK files into `.makeshift-bootstrap/`. It refuses to overwrite an existing copy. Review and version these files alongside the project. The second command removes verified generated links before switching sources.

Replace the local `makeshift2` entry in `.deps` with a Git source accessible to the build machines. Keep the destination consistent with the makefile. For example, replace the illustrative URL below with your own trusted mirror.

```ini
@destination = dep/
makeshift2 = git:https://example.org/team/makeshift2.git | branch:main
```

Run `makeshift deps lock`, review the pinned revision, then commit the bootstrap directory, makefile, manifest and lock. A fresh clone can now run `make DEPS_FROZEN=1` with Git, a shell, GNU Make and the compiler. To prepare sources independently, use `sh .makeshift-bootstrap/deps.sh resolve --frozen`. Once cached, add `DEPS_OFFLINE=1` to Make. The vendored resolver stays pinned to the files in the consumer repository. Update it explicitly using a separate scratch directory and review the diff.

## Resolver defaults and previews

Optional `$MAKESHIFT_HOME/config` (normally `~/.makeshift/config`) accepts only global settings. Relative paths there start in the configuration directory. Project settings take precedence. CLI overrides have highest priority. For example, set `@cache = cache` and `@offline = true` on separate lines to use a pre-populated cache. Project `.deps.local` overrides are path-only.

```sh
makeshift deps --dry-run resolve --format tsv
makeshift deps --dry-run update shocktest
makeshift deps resolve shocktest
makeshift deps --manifest ../consumer/.deps list --format text
makeshift deps resolve --cache ../cache --destination dep --links auto
```

A preview inspects local state without contacting remotes or changing project files. Unresolved moving revisions appear as planned with an unknown revision. Named resolution prepares just that entry. A complete resolution regenerates the include mapping. `--manifest` selects a file named `.deps` and anchors project paths in its directory. Relative command-line paths start in the calling directory. `--destination` changes the default link root and preserves explicit link destinations. Supply the same override during cleanup of external links. `--links` accepts `auto`, `none`, `symlink` or `junction` subject to platform support.

Use `--format text` or `--format tsv` with `list`, `check` or a preview. TSV columns are name, status, revision, pin, source and destination. Missing fields use a dash. Control characters in values are rejected.
