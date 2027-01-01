# Dotfiles

Development environment setup for native Linux and WSL2. Installs packages,
tools, and shell configuration with a single script. The script detects WSL
vs. native Linux automatically and is safe to re-run to update an existing
environment.

## Supported Distributions

| Distribution | Package Manager |
|---|---|
| Ubuntu | apt |
| Debian | apt |
| Linux Mint | apt |
| Fedora | dnf |
| Arch Linux | pacman |
| Manjaro | pacman |
| openSUSE Tumbleweed / Leap / MicroOS | zypper |
| Derivatives (Pop!_OS, Kali, EndeavourOS, etc.) | detected via `ID_LIKE` |

## Quick Start

```bash
mkdir -p $HOME/dev && \
  cd $HOME/dev && \
  git clone https://github.com/conwaywong/dotfiles.git && \
  cd dotfiles && ./setup.sh
```

### Options

Run `./setup.sh --help` for all options. Common safe modes:

```bash
# Preview choices without changing the system
./setup.sh --dry-run

# Avoid broad or optional system changes
./setup.sh --no-system-upgrade --no-docker --no-chrome --no-nvidia

# Native server without a desktop
./setup.sh --headless
```

Package removal and fixed WSL DNS are opt-in via `--remove-unwanted` and
`--configure-wsl-dns` (the latter is ignored outside WSL).

### Desktop vs. headless

GUI components (meld, `wl-clipboard`/`xclip`, Google Chrome, and fonts) are
installed only on desktops. WSL2 (with WSLg) always counts as a desktop. On
native Linux, the script treats the machine as a desktop when `DISPLAY` or
`WAYLAND_DISPLAY` is set, or the systemd default target is `graphical.target`.
Override the detection with `--headless` or `--desktop`. On headless machines,
git's meld-based `difftool`/`mergetool` settings won't work.

### Updating

Re-run `./setup.sh` (after `git pull`) to update an existing environment:

- Tools already at their pinned version are skipped; older ones are replaced.
- Miniconda is updated in place (`-u`) when its conda is older than the pinned
  release. Newer installs are left alone.
- Prezto, conda-zsh-completion, and TPM are moved to their pinned commits.
- Dotfiles are re-stowed, which also removes links to files deleted from this
  repository. Anything that would block stow (regular files, directories,
  foreign or broken symlinks) is removed if identical to the repository copy,
  otherwise backed up as `<file>.bak.<timestamp>`. Directory links into this
  repository from an earlier stow run are replaced with real directories.
  Setup stops with an error if a stowed directory such as `~/.config` is a
  symlink to somewhere else, because stow cannot link into it.
- Google Chrome is skipped if already installed; it updates through its own
  package repository.

## What Gets Installed

### System Packages

Core utilities installed across all distros:

| Tool | Description |
|---|---|
| bat | `cat` with syntax highlighting |
| btop | Interactive process viewer (`top` replacement) |
| fd | Fast `find` alternative |
| fzf | Fuzzy finder with shell integration |
| jq | JSON processor |
| meld | Visual diff and merge tool (desktop only) |
| ripgrep | Fast `grep` alternative |
| silversearcher-ag | `ag` code search tool (not packaged for openSUSE Tumbleweed) |
| stow | Symlink farm manager (used to deploy dotfiles) |
| tidy | HTML/XML formatter |
| tldr | Simplified man pages (`tealdeer` on openSUSE) |
| tmux | Terminal multiplexer |
| zoxide | Smart `cd` replacement |
| zsh | Z shell |
| wl-clipboard / xclip | Wayland and X11 clipboard support for Neovim/tmux (desktop only) |

### Applications

Downloaded and installed from upstream releases:

| Application | Version | Notes |
|---|---|---|
| Neovim | v0.13.0 | Installed to `/opt/nvim/` |
| Miniconda | py314_26.10.0-0 (Python 3.14) | Installed to `~/.miniconda/` |
| uv | 0.14.0 | Python package manager, installed to `~/.local/bin/` |
| fzf | v0.77.0 | Installed to `~/.local/bin/` |
| Lazygit | v0.69.0 | Installed to `~/.local/bin/` |
| Zoxide | v0.11.0 | Installed to `~/.local/bin/` |
| Nerd Fonts (Symbols Only) | v3.5.1 | Installed to `/usr/share/fonts/nerdfonts/` (desktop only) |
| Google Chrome | stable | Desktop only; skipped on Arch (install via AUR: `yay -S google-chrome`) |

Shell and tmux plugins are cloned at pinned commits:
[Prezto](https://github.com/sorin-ionescu/prezto) (bundles Powerlevel10k
v1.21.0), [conda-zsh-completion](https://github.com/conda-incubator/conda-zsh-completion)
v0.13, and [TPM](https://github.com/tmux-plugins/tpm).

#### Upgrade notes

- **Zoxide 0.11** stores its database as plain text (`db.txt`). An existing
  `db.zo` is migrated automatically on first use.
- **Miniconda** now ships Python 3.14 as the `base` interpreter. An existing
  `~/.miniconda` with an older conda is updated in place by `setup.sh`.
- **Neovim 0.13** moves `stdpath("log")` to `stdpath("state")/logs`, and `Q`
  now adds a multicursor instead of replaying the last macro (use `@@`).

### Docker

Docker is installed with its buildx and compose plugins: Docker CE from
Docker's repository on Debian, Ubuntu, and Fedora, and the distribution's own
packages on Arch and openSUSE. The current user is added to the `docker`
group. Without systemd (containers, or WSL with systemd disabled) the Docker
service is not enabled or started; start the daemon manually.

### NVIDIA / CUDA (x86_64)

Detected automatically:

- **WSL2:** when `/mnt/c/Windows/System32/nvidia-smi.exe` exists (the Windows
  host provides the driver). Uses NVIDIA's `wsl-ubuntu` repository on
  Debian/Ubuntu.
- **Native Linux:** when a working `nvidia-smi` is present. The script does
  **not** install GPU drivers. Install your distribution's NVIDIA driver
  first, then re-run `setup.sh`. If the script finds an NVIDIA GPU (via
  `lspci`) without a working driver, it logs a notice and skips CUDA. On
  Debian/Ubuntu it picks the matching native repository (e.g. `ubuntu2404`,
  `debian13`), including for derivatives such as Linux Mint and Pop!_OS.

Installs:

- `cuda-toolkit-13` (latest CUDA 13.x available for the distribution)
- `nvtop`
- NVIDIA Container Toolkit 1.20.3 (configured for Docker)

Use `--no-nvidia` (or `NVIDIA_SKIP=true`) to skip.

## Shell Configuration

**Shell:** Zsh with [Prezto](https://github.com/sorin-ionescu/prezto)

**Theme:** [Powerlevel10k](https://github.com/romkatv/powerlevel10k)

**Prezto modules loaded:** `environment`, `history`, `directory`,
`syntax-highlighting`, `ssh`, `utility`, `completion`,
`history-substring-search`, `prompt`, `conda-zsh-completion`, `tmux`

**Integrations configured in `~/.zshrc`:**

- **fzf** — key bindings and fuzzy tab completion
- **Conda** — shell hook for environment activation
- **uv** — shell completion for `uv` and `uvx`
- **Zoxide** — replaces `cd` with smart directory jumping (`z`)
- **Docker** — tab completion via `~/.docker/completions/`
- **Tmux** — auto-starts a session on terminal launch

**Useful aliases (`.bash_aliases` and `.zsh_aliases`):**

| Alias | Command |
|---|---|
| `update` | Distro-appropriate full system upgrade |
| `cat` | `bat` or `batcat` (if installed) |
| `top` | `btop` (if installed) |
| `fd` | `fdfind` (if `fd` is not installed) |
| `cd` | `z` (zoxide, zsh only) |
| `lg` | `lazygit` (zsh only) |
| `vi` / `vim` | `nvim` (zsh only) |
| `ll` | `ls -alh` |

Optional aliases are defined only when their underlying commands are available.

### PATH

`~/.local/bin`, `/opt/nvim/bin`, and Java/Maven paths
(`/opt/java/jdk-current/bin`, `/opt/maven/current/bin`) are added via
`~/.zshenv`.

## Tmux Configuration

- **Prefix:** `Ctrl+S`
- **Theme:** [Catppuccin](https://github.com/catppuccin/tmux) v2.3.2
- **Plugins:** `vim-tmux-navigator`, `tpm`
- **Status bar:** top-positioned, shows current application name
- **Mouse:** enabled
- **Windows:** numbered from 1, auto-renumbered on close
- **Reload config:** `prefix + r`

## Neovim Configuration

Based on [LazyVim](https://www.lazyvim.org/) (requires Neovim >= 0.11.2).
Plugin versions are pinned in `nvim/.config/nvim/lazy-lock.json`; run
`:Lazy restore` to match the lock file or `:Lazy update` to refresh it.

- **Extras:** see `nvim/.config/nvim/lazyvim.json`
- **Colorscheme:** tokyonight-night
- **File explorer:** mini.files (`<leader>e`, `<leader>E`, `<leader>fm`)

## OpenCode Configuration

`~/.config/opencode/opencode.jsonc` (stowed from `opencode/.config/opencode/`)
is the shared base configuration: TFD providers, default models, and provider
policies. It reads the following environment variables:

- `SAIC_AI_API_BASE_URL`: TFD API endpoint
- `SAIC_AI_API_KEY`: TFD API key

The base config intentionally defines **no MCP servers**. MCP servers and other
personal customizations belong in a per-user directory selected with
`OPENCODE_CONFIG_DIR`.

### Personal config directory

`OPENCODE_CONFIG_DIR` makes OpenCode load configuration from the directory you
choose **instead of** the default `~/.config/opencode` global directory. To
keep the shared base config and layer personal settings on top, link it into
that directory as `opencode.json`, then create your own `opencode.jsonc`:

```bash
mkdir -p "$HOME/.config/opencode-custom"
ln -s "$HOME/.config/opencode/opencode.jsonc" \
  "$HOME/.config/opencode-custom/opencode.json"
```

The OpenCode CLI reads its terminal preferences from `cli.json` in that same
directory, so copy it too if you have one:

```bash
cp "$HOME/.config/opencode/cli.json" \
  "$HOME/.config/opencode-custom/cli.json"
```

Set the environment variable in `~/.zshenv_ext` so every shell picks it up:

```bash
export OPENCODE_CONFIG_DIR="$HOME/.config/opencode-custom"
```

OpenCode runs a shared background service that captures its environment when
it starts, so exporting the variable in a shell is not enough — a running
service keeps the environment it was launched with. Persist the variable in the
service config once (and again if you ever change the directory):

```bash
opencode service set env OPENCODE_CONFIG_DIR "$HOME/.config/opencode-custom"
opencode service restart
```

The service stores the variable in `service.json` inside the config directory
(`$OPENCODE_CONFIG_DIR/service.json`, which also honors `OPENCODE_CONFIG_DIR`)
and applies it on every start.

OpenCode loads both files from that directory, with `opencode.jsonc` overriding
`opencode.json` on conflicts; non-conflicting base settings (providers, models)
are preserved. Project `opencode.json(c)` files still override both.

#### Why the symlink?

The symlink is a workaround for OpenCode V2 behavior (verified on v2.7.0):
`OPENCODE_CONFIG_DIR` **replaces** the default `~/.config/opencode` global
directory rather than layering on top of it. Pointing it at an empty directory
hides the base config entirely, including its providers, commands, agents,
MCP servers, and `cli.json`. V1 treated the custom directory as additive; V2
dropped `OPENCODE_CONFIG_DIR` from the docs, and upstream
[opencode#32825](https://github.com/anomalyco/opencode/issues/32825) tracks the
behavior change.

Linking the base config into the personal directory as `opencode.json` keeps
both layers: OpenCode still loads `opencode.json` followed by `opencode.jsonc`
from inside `OPENCODE_CONFIG_DIR`, and the latter wins on conflicts. If V2 gains
additive config-directory support, the symlink can be dropped.

Put personal MCP servers and any other custom settings in
`~/.config/opencode-custom/opencode.jsonc`:

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "context7": {
        "type": "remote",
        "url": "https://mcp.context7.com/mcp"
      },
      "browse": {
        "type": "local",
        "command": ["/home/you/.local/bin/browse", "mcp"],
        "cwd": "/home/you",
        "pool": true,
        "environment": { "OPENCODE_BROWSER_RUNTIME": "auto-update" }
      }
    }
  }
}
```

Do not use `opencode mcp add --global` in this setup: it writes to
`$OPENCODE_CONFIG_DIR/opencode.json`, which is the symlink back to the base
config. Edit `opencode.jsonc` by hand (or run `opencode mcp add` without
`--global` for a project-local server) so personal MCP servers stay out of this
repository.

## Git Configuration

- **Diff/merge tool:** Meld (3-way merge)
- **Credentials:** saved with the `store` helper (plaintext in `~/.git-credentials`)
- **Auto-prune:** remote branches pruned on fetch

Aliases:

| Alias | Expands to |
|---|---|
| `git st` | `git status -bs` |
| `git co` | `git checkout` |
| `git d` | `git diff` |
| `git dt` | `git difftool` |
| `git ls` | Decorated one-line log |
| `git ll` | Decorated log with file stats |

## WSL2-Specific Setup

When running under WSL2, the script additionally:

- Sets `appendWindowsPath = false` in `/etc/wsl.conf` to prevent Windows
  `PATH` pollution
- Optionally disables auto-generated `/etc/resolv.conf` and sets DNS to `8.8.8.8`
  when `--configure-wsl-dns` is supplied
- Links `cmd.exe` to `~/.local/bin/cmd.exe`
- Sets `BROWSER` to `/mnt/c/Windows/explorer.exe` for opening URLs in the Windows default browser
- Sets `XDG_RUNTIME_DIR` to `/mnt/wslg/runtime-dir`

## Post-Install Steps

### Extend environment variables

Create `~/.zshenv_ext` to add machine-specific settings (automatically sourced
by `~/.zshenv`):

```bash
# Example ~/.zshenv_ext
export MY_TOKEN=...
export CUSTOM_PATH=...
```

### Create an SSH key

```bash
. /etc/os-release; ssh-keygen -t ed25519 -C "$USER@$(hostname)-$NAME-$VERSION_ID"
```

## Repository Structure

```
dotfiles/
├── bash/        Bash configuration
├── conda/       Conda configuration (.condarc)
├── fonts/       Nerd Font symbols config (deployed via stow)
├── git/         Git configuration (.gitconfig)
├── nvim/        Neovim configuration (LazyVim-based, Lua)
├── opencode/    OpenCode base configuration (opencode.jsonc)
├── podman/      Podman container configuration
├── prettier/    Prettier code formatter config
├── screen/      GNU Screen configuration
├── tmux/        Tmux configuration (.tmux.conf)
├── vim/         Vim configuration (.vimrc)
├── zsh/         Zsh configuration (.zshrc, .zshenv, .zpreztorc, .zsh_aliases, .p10k.zsh)
├── scripts/     Release/checksum validation utilities
└── setup.sh     Main install and configuration script
```


## Development and Validation

GitHub Actions runs Bash, Zsh, tmux, ShellCheck, dry-run, and pinned-release
validation. `scripts/check-releases.py` verifies the GitHub release assets and
the Miniconda installers against the SHA-256 values in `setup.sh`. Run the
portable checks locally with:

```bash
bash -n setup.sh
git diff --check
./setup.sh --dry-run
python3 scripts/check-releases.py
```

Behind a TLS-inspecting proxy, point Python at the system CA bundle:
`SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt python3 scripts/check-releases.py`.

Downloaded release archives are pinned and SHA-256 verified. Renovate monitors
pinned GitHub releases (including the lazy.nvim bootstrap version and the
catppuccin/tmux tag); Dependabot monitors GitHub Actions. Renovate does not
update checksums, Miniconda, git commit pins, or the NVIDIA toolkit version.
Update those by hand and re-run `scripts/check-releases.py`.
