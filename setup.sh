#!/bin/bash

# WSL/Linux Development Environment Setup Script
# This script installs and configures a complete development environment
# for WSL2 or native Linux systems (Ubuntu/Debian/Fedora/Arch/openSUSE).
# It is safe to re-run: subsequent runs update an existing environment to the
# versions pinned below.

set -eo pipefail # Exit on error and pipe failures

# =============================================================================
# Configuration Variables
# =============================================================================

readonly NVIDIA_TOOLKIT_VERSION="1.20.3-1"
readonly CUDA_TOOLKIT_VERSION="13"
readonly NEOVIM_VERSION="v0.13.0"
readonly FZF_VERSION="v0.77.0"
readonly NERD_FONTS_VERSION="v3.5.1"
readonly LAZYGIT_VERSION="v0.69.0"
readonly ZOXIDE_VERSION="v0.11.0"
readonly UV_VERSION="0.14.0"
readonly TREE_SITTER_VERSION="v0.27.3"
readonly MINICONDA_VERSION="py314_26.10.0-0"
readonly PREZTO_COMMIT="a7c61670c3492358bfe1dd793cb891987bbb4f49"
readonly CONDA_ZSH_COMPLETION_COMMIT="298d793bd8965160036200be4ef53fe179ebf2d6"
readonly TPM_COMMIT="e261deb1b47614eed3400089ce7197dc68acc4eb"

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly DOTFILES_DIR

DRY_RUN=false
INSTALL_DOCKER=true
INSTALL_CHROME=true
RUN_SYSTEM_UPGRADE=true
REMOVE_UNWANTED=false
CONFIGURE_WSL_DNS=false
HEADLESS=auto
INSTALL_TREE_SITTER_RELEASE=false

usage() {
  cat <<'EOF'
Usage: ./setup.sh [options]

Runs on WSL2 and native Linux. Re-running updates an existing environment.

Options:
  --dry-run              Show the selected operations without changing the system
  --no-docker            Skip Docker installation and configuration
  --no-chrome            Skip Google Chrome installation
  --no-system-upgrade    Install packages without upgrading the whole system
  --remove-unwanted      Remove optional packages such as Snap, CUPS, and apport
  --configure-wsl-dns    Replace WSL resolv.conf with a fixed 8.8.8.8 configuration (WSL only)
  --no-nvidia            Skip CUDA and NVIDIA Container Toolkit installation
  --headless             Skip GUI components (meld, clipboard tools, Chrome, fonts)
  --desktop              Install GUI components even if no graphical session is detected
  -h, --help             Show this help
EOF
}

parse_args() {
  while (($#)); do
    case "$1" in
    --dry-run) DRY_RUN=true ;;
    --no-docker) INSTALL_DOCKER=false ;;
    --no-chrome) INSTALL_CHROME=false ;;
    --no-system-upgrade) RUN_SYSTEM_UPGRADE=false ;;
    --remove-unwanted) REMOVE_UNWANTED=true ;;
    --configure-wsl-dns) CONFIGURE_WSL_DNS=true ;;
    --no-nvidia) NVIDIA_SKIP=true ;;
    --headless) HEADLESS=true ;;
    --desktop) HEADLESS=false ;;
    -h | --help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
  done
}

configure_architecture() {
  case "$(uname -m)" in
  x86_64 | amd64)
    ARCH="x86_64"; DEB_ARCH="amd64"; FZF_ARCH="amd64"; RUST_ARCH="x86_64"
    ;;
  aarch64 | arm64)
    ARCH="arm64"; DEB_ARCH="arm64"; FZF_ARCH="arm64"; RUST_ARCH="aarch64"
    ;;
  *) error "Unsupported architecture: $(uname -m). Supported: x86_64, arm64" ;;
  esac
}

sha_for() {
  local application="$1"
  case "${application}:${ARCH}" in
  neovim:x86_64) echo "c5729f72f4e1928b5a986237f6b9e0751471724734389c3d6110dab857a805a0" ;;
  neovim:arm64) echo "2b7008f7f7dbf794b5d9e9a21422d629b4e46df98954b67eca1e0700c21f98b8" ;;
  fzf:x86_64) echo "20d43040c0e5f188a0c7b24590dd77b7a8ad511dadd37407312ecbdeb7a28831" ;;
  fzf:arm64) echo "9411e9793b2f01e355b01ff20e9ebf31eed485b8ff85c9fd9ce0e8ef22f52c3e" ;;
  lazygit:x86_64) echo "d4455e225c3bf0647175fec5469ba0bd0e356f165d6606c0ea7691d7d1f08108" ;;
  lazygit:arm64) echo "ab0770a6fc15f30642f0840b7fa36c50f718b153c4c1d5f81516249b8b3f6f93" ;;
  zoxide:x86_64) echo "566b8401ac2bf1bb8e3c7f823fc7061624b86ad330862ba99bcebd478dce19b0" ;;
  zoxide:arm64) echo "e45793bd38b9ef8aedfda080180a8e34a34ff09a66b0c01f4c610d7ef0ee1bf5" ;;
  uv:x86_64) echo "5ef099434875a9c9178db4c6d058b829f9b0619aaf9258ee38dec848acc216b9" ;;
  uv:arm64) echo "8c02faed8eca1fba99194a9ee56c4795ff78d894bb28559cc2898257d7a88fef" ;;
  tree-sitter:x86_64) echo "7e2749220beb2aa6cfdde777b71539bd6dfbbcaf6ad5ecf5c2fe19eeeabb2c6e" ;;
  tree-sitter:arm64) echo "e6f441fac912f570d5acb20102207d72ed7dd45ce4f14db6396e1a72efbbb1e5" ;;
  nerd-fonts:*) echo "fdca3682534f6f65e1ccb2345b0362ccf67d9b8eca7c8025330946e93e2473bc" ;;
  nerd-fonts-config:*) echo "883f3ea0ca0874c567d9414be319de7a54d64f4a30aaa87f2ad4066da1687c07" ;;
  miniconda:x86_64) echo "50bc62219212e1bc438481572c16323340077cefbaa56956308473f89821ecfc" ;;
  miniconda:arm64) echo "aa39026d45e5917b13546c52797d8bfc666e64bb2640e4459a75debed2cb6a97" ;;
  *) error "No checksum configured for ${application} on ${ARCH}" ;;
  esac
}

# =============================================================================
# Utility Functions
# =============================================================================

log() {
  echo -e "\033[32m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" >&2
  echo -e "🔧 [$(date +'%Y-%m-%d %H:%M:%S')] $*" >&2
  echo -e "\033[32m━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━\033[0m" >&2
  echo >&2
}

error() {
  echo -e "\033[31m╔════════════════════════════════════════════════════════════════════════════╗\033[0m" >&2
  echo -e "❌ [$(date +'%Y-%m-%d %H:%M:%S')] ERROR: $*" >&2
  echo -e "\033[31m╚════════════════════════════════════════════════════════════════════════════╝\033[0m" >&2
  echo >&2
  exit 1
}

is_wsl() {
  # Debian 13 has observed to create WSLInterop-late file, so check for glob
  ls -d -- /proc/sys/fs/binfmt_misc/WSLInterop* >/dev/null 2>&1
  return $?
}

command_exists() {
  command -v "$1" >/dev/null 2>&1
}

# Succeeds when systemd is the running init system. It is not in containers
# or in WSL distributions that have systemd disabled.
has_systemd() {
  [ -d /run/systemd/system ]
}

# Runs the given systemctl actions on the Docker service, if systemd is running.
docker_service() {
  if ! has_systemd; then
    log "systemd is not running; skipping 'systemctl $* docker'. Start the Docker daemon manually."
    return
  fi
  local action
  for action in "$@"; do
    sudo systemctl "$action" docker
  done
}

detect_environment() {
  if is_wsl; then ENVIRONMENT=wsl; else ENVIRONMENT=native; fi

  if [ "$HEADLESS" = auto ]; then
    if [ "$ENVIRONMENT" = wsl ] || [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] ||
      [ "$(systemctl get-default 2>/dev/null || true)" = graphical.target ]; then
      HEADLESS=false
    else
      HEADLESS=true
    fi
  fi

  # WSL uses the Windows host driver; native Linux needs a distro driver that
  # this script does not install, so CUDA is only added when one is working.
  if [ -n "${NVIDIA_SKIP:-}" ]; then
    NVIDIA_STATUS=disabled
  elif [ "$ARCH" != x86_64 ]; then
    NVIDIA_STATUS=unsupported-arch
  elif [ "$ENVIRONMENT" = wsl ]; then
    if [ -f "/mnt/c/Windows/System32/nvidia-smi.exe" ]; then NVIDIA_STATUS=available; else NVIDIA_STATUS=absent; fi
  elif command_exists nvidia-smi && nvidia-smi >/dev/null 2>&1; then
    NVIDIA_STATUS=available
  elif command_exists lspci && grep -qi 'nvidia' <<<"$(lspci 2>/dev/null)"; then
    NVIDIA_STATUS=no-driver
  else
    NVIDIA_STATUS=absent
  fi
}

nvidia_exists() {
  [ "$NVIDIA_STATUS" = available ]
}

# Prints the NVIDIA CUDA repository name for Debian/Ubuntu-family systems,
# e.g. wsl-ubuntu, ubuntu2404, or debian12.
cuda_repo_debian() {
  if [ "$ENVIRONMENT" = wsl ]; then
    echo wsl-ubuntu
    return
  fi

  local ubuntu_version="" debian_version=""
  if [ "$ID" = ubuntu ]; then
    ubuntu_version="${VERSION_ID//./}"
  elif [ "$ID" = debian ]; then
    debian_version="${VERSION_ID%%.*}"
  else
    case "${UBUNTU_CODENAME:-}" in
    noble) ubuntu_version=2404 ;;
    jammy) ubuntu_version=2204 ;;
    focal) ubuntu_version=2004 ;;
    esac
    case "${DEBIAN_CODENAME:-}" in
    trixie) debian_version=13 ;;
    bookworm) debian_version=12 ;;
    bullseye) debian_version=11 ;;
    esac
  fi

  if [ -n "$ubuntu_version" ]; then
    echo "ubuntu${ubuntu_version}"
  elif [ -n "$debian_version" ]; then
    echo "debian${debian_version}"
  else
    error "Cannot determine NVIDIA CUDA repository for ${PRETTY_NAME:-$ID}; re-run with --no-nvidia"
  fi
}

# Succeeds when the binary reports exactly the given version.
has_version() {
  local binary="$1" version="$2"
  [ -x "$binary" ] && grep -qwF -- "$version" <<<"$("$binary" --version 2>/dev/null)"
}

# Succeeds when apt has an installable candidate for the package.
apt_has_package() {
  local candidate
  candidate="$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2}')"
  [ -n "$candidate" ] && [ "$candidate" != "(none)" ]
}

# Installs tree-sitter-cli from apt, or marks it for installation from the
# upstream release on releases that do not package it (e.g. Debian 12).
install_tree_sitter_cli_apt() {
  if apt_has_package tree-sitter-cli; then
    sudo apt-get install -y tree-sitter-cli
  else
    log "tree-sitter-cli is not packaged for ${PRETTY_NAME:-$ID}; installing the upstream release instead"
    INSTALL_TREE_SITTER_RELEASE=true
  fi
}

# Prints the desktop-only packages to install, if any.
gui_packages() {
  if [ "$HEADLESS" = false ]; then echo "meld wl-clipboard xclip"; fi
}

download_and_verify() {
  local url="$1" output="$2" checksum="$3"
  curl --fail --location --retry 3 --retry-all-errors --output "$output" "$url"
  printf '%s  %s\n' "$checksum" "$output" | sha256sum --check --status ||
    error "Checksum verification failed for $output"
}

# Clones a repository, or moves an existing clone, to the pinned commit.
clone_pinned() {
  local repository="$1" destination="$2" commit="$3" recursive="${4:-false}"
  if [ ! -d "$destination/.git" ]; then
    git clone --filter=blob:none "$repository" "$destination"
  elif [ "$(git -C "$destination" rev-parse HEAD)" = "$commit" ]; then
    return
  else
    git -C "$destination" fetch --quiet origin
  fi
  git -C "$destination" checkout --quiet --detach "$commit"
  if [ "$recursive" = true ]; then
    git -C "$destination" submodule update --init --recursive
  fi
}

print_dry_run() {
  cat <<EOF
Dry run: no changes will be made.
Distribution: ${PRETTY_NAME:-$ID}
Architecture: $ARCH
Environment: $ENVIRONMENT
Headless: $HEADLESS
Docker: $INSTALL_DOCKER
Chrome: $INSTALL_CHROME
System upgrade: $RUN_SYSTEM_UPGRADE
Remove optional packages: $REMOVE_UNWANTED
Configure fixed WSL DNS: $CONFIGURE_WSL_DNS
NVIDIA/CUDA: $NVIDIA_STATUS
EOF
}

# =============================================================================
# Package Installation Functions
# =============================================================================

install_docker_debian() {
  log "Installing Docker for Debian/Ubuntu..."

  # Add Docker's official GPG key and repository
  sudo install -m 0755 -d /etc/apt/keyrings

  # Determine the correct repository URL based on distribution
  if grep -q "ubuntu" /etc/os-release; then
    REPO_URL="https://download.docker.com/linux/ubuntu"
    log "Detected Ubuntu - using Ubuntu repository"
  else
    REPO_URL="https://download.docker.com/linux/debian"
    log "Detected Debian - using Debian repository"
  fi

  sudo curl -fsSL ${REPO_URL}/gpg -o /etc/apt/keyrings/docker.asc
  sudo chmod a+r /etc/apt/keyrings/docker.asc

  # shellcheck source=/dev/null
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] ${REPO_URL} $(. /etc/os-release && echo "${DEBIAN_CODENAME:-${UBUNTU_CODENAME:-$VERSION_CODENAME}}") stable" |
    sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

  sudo apt-get update

  sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

  # Configure Docker group
  sudo groupadd docker 2>/dev/null || true # Don't fail if group exists
  sudo usermod -aG docker "$USER"
}

install_nvidia_debian() {
  local cuda_repo
  cuda_repo="$(cuda_repo_debian)"
  log "Installing NVIDIA CUDA toolkit for Debian/Ubuntu (${cuda_repo})..."
  wget "https://developer.download.nvidia.com/compute/cuda/repos/${cuda_repo}/x86_64/cuda-keyring_1.1-1_all.deb"
  sudo dpkg -i cuda-keyring_1.1-1_all.deb
  sudo apt-get update
  sudo apt-get -y install "cuda-toolkit-${CUDA_TOOLKIT_VERSION}" nvtop
  rm -f cuda-keyring_1.1-1_all.deb

  # Install NVIDIA Container Toolkit
  install_nvidia_container_toolkit_debian
}

install_nvidia_container_toolkit_debian() {
  log "Installing NVIDIA Container Toolkit for Debian/Ubuntu..."

  curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey |
    sudo gpg --batch --yes --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg

  curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list |
    sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' |
    sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list

  sudo apt-get update
  sudo apt-get install -y \
    "nvidia-container-toolkit=${NVIDIA_TOOLKIT_VERSION}" \
    "nvidia-container-toolkit-base=${NVIDIA_TOOLKIT_VERSION}" \
    "libnvidia-container-tools=${NVIDIA_TOOLKIT_VERSION}" \
    "libnvidia-container1=${NVIDIA_TOOLKIT_VERSION}"

  if [ "$INSTALL_DOCKER" = true ]; then
    sudo nvidia-ctk runtime configure --runtime=docker
    docker_service restart
  fi
}

install_ubuntu_packages() {
  log "Installing packages for Ubuntu..."

  sudo apt-get update
  if [ "$RUN_SYSTEM_UPGRADE" = true ]; then sudo apt-get upgrade -y; fi

  # Install essential development packages
  # shellcheck disable=SC2046
  sudo apt-get install -y \
    bat btop build-essential ca-certificates curl fd-find ffmpeg \
    jid jq libgoogle-perftools-dev npm pciutils perl python3-venv ripgrep \
    silversearcher-ag stow tidy tldr-py tmux universal-ctags unzip \
    wget zip zsh $(gui_packages)
  install_tree_sitter_cli_apt

  # Remove unwanted packages
  if [ "$REMOVE_UNWANTED" = true ]; then
    local unwanted=(apport cups snapd unattended-upgrades)
    if [ "$ENVIRONMENT" = wsl ]; then unwanted+=(wsl-pro-service); fi
    sudo apt autoremove -y --purge "${unwanted[@]}" || true
  fi

  if [ "$INSTALL_DOCKER" = true ]; then install_docker_debian; fi

  # Install NVIDIA support if available
  if nvidia_exists; then
    install_nvidia_debian
  fi
}

install_debian_packages() {
  log "Installing packages for Debian..."

  sudo apt-get update
  if [ "$RUN_SYSTEM_UPGRADE" = true ]; then sudo apt-get upgrade -y; fi

  # Install essential development packages
  # shellcheck disable=SC2046
  sudo apt-get install -y \
    bat btop build-essential ca-certificates curl fd-find ffmpeg \
    google-perftools gpg jid jq npm pciutils perl pkexec polkitd python3-venv ripgrep \
    silversearcher-ag stow tidy tldr-py tmux universal-ctags unzip \
    wget zip zsh $(gui_packages)
  install_tree_sitter_cli_apt

  if [ "$INSTALL_DOCKER" = true ]; then install_docker_debian; fi

  # Install NVIDIA support if available
  if nvidia_exists; then
    install_nvidia_debian
  fi
}

install_docker_fedora() {
  log "Installing Docker for Fedora..."

  sudo dnf -y install dnf-plugins-core
  sudo dnf-3 -y config-manager --add-repo https://download.docker.com/linux/fedora/docker-ce.repo
  sudo dnf -y install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

  # Configure Docker
  sudo groupadd docker 2>/dev/null || true
  sudo usermod -aG docker "$USER"
  docker_service enable start
}

install_nvidia_fedora() {
  log "Installing NVIDIA CUDA toolkit for Fedora..."

  # Detect Fedora version for the correct repo URL
  local fedora_version
  # shellcheck source=/dev/null
  fedora_version=$(. /etc/os-release && echo "$VERSION_ID")

  # Install CUDA toolkit
  sudo dnf -y config-manager addrepo --overwrite --from-repofile "https://developer.download.nvidia.com/compute/cuda/repos/fedora${fedora_version}/x86_64/cuda-fedora${fedora_version}.repo"
  sudo dnf clean all
  sudo dnf -y install "cuda-toolkit-${CUDA_TOOLKIT_VERSION}" nvtop

  # Install NVIDIA Container Toolkit
  install_nvidia_container_toolkit_fedora
}

install_nvidia_container_toolkit_fedora() {
  log "Installing NVIDIA Container Toolkit for Fedora..."

  curl -s -L https://nvidia.github.io/libnvidia-container/stable/rpm/nvidia-container-toolkit.repo |
    sudo tee /etc/yum.repos.d/nvidia-container-toolkit.repo

  sudo dnf install -y \
    "nvidia-container-toolkit-${NVIDIA_TOOLKIT_VERSION}" \
    "nvidia-container-toolkit-base-${NVIDIA_TOOLKIT_VERSION}" \
    "libnvidia-container-tools-${NVIDIA_TOOLKIT_VERSION}" \
    "libnvidia-container1-${NVIDIA_TOOLKIT_VERSION}"

  if [ "$INSTALL_DOCKER" = true ]; then
    sudo nvidia-ctk runtime configure --runtime=docker
    docker_service restart
  fi
}

install_fedora_packages() {
  log "Installing packages for Fedora..."

  if [ "$RUN_SYSTEM_UPGRADE" = true ]; then sudo dnf update -y; fi

  # Install essential development packages
  # shellcheck disable=SC2046
  sudo dnf install -y \
    bat btop ctags curl @development-tools e2fsprogs fd-find ffmpeg gperftools hostname \
    jq npm pciutils perl procps-ng python3-virtualenv ripgrep \
    the_silver_searcher stow tidy tldr tmux tree-sitter-cli unzip \
    wget zip zsh $(gui_packages)

  if [ "$INSTALL_DOCKER" = true ]; then install_docker_fedora; fi

  # Remove unwanted packages
  if [ "$REMOVE_UNWANTED" = true ]; then
    sudo dnf remove -y --noautoremove snapd unattended-upgrades || true
  fi

  # Install NVIDIA support if available
  if nvidia_exists; then
    install_nvidia_fedora
  fi
}

install_docker_arch() {
  log "Installing Docker for Arch Linux..."

  sudo pacman -S --noconfirm --needed docker docker-buildx docker-compose

  # Configure Docker group
  sudo groupadd docker 2>/dev/null || true
  sudo usermod -aG docker "$USER"
  docker_service enable start
}

install_nvidia_container_toolkit_arch() {
  log "Installing NVIDIA Container Toolkit for Arch Linux..."

  sudo pacman -S --noconfirm --needed nvidia-container-toolkit
  if [ "$INSTALL_DOCKER" = true ]; then
    sudo nvidia-ctk runtime configure --runtime=docker
    docker_service restart
  fi
}

install_nvidia_arch() {
  log "Installing NVIDIA CUDA toolkit for Arch Linux..."

  sudo pacman -S --noconfirm --needed cuda nvtop
  install_nvidia_container_toolkit_arch
}

install_arch_packages() {
  log "Installing packages for Arch Linux..."

  if [ "$RUN_SYSTEM_UPGRADE" = true ]; then sudo pacman -Syu --noconfirm; fi

  # shellcheck disable=SC2046
  sudo pacman -S --noconfirm --needed \
    bat btop base-devel ctags curl fd ffmpeg gperftools \
    jq npm pciutils perl python ripgrep \
    the_silver_searcher stow tidy tldr tmux unzip \
    wget zip zsh $(gui_packages)

  if [ "$INSTALL_DOCKER" = true ]; then install_docker_arch; fi

  if nvidia_exists; then
    install_nvidia_arch
  fi
}

install_docker_opensuse() {
  log "Installing Docker for openSUSE..."

  # Docker's own SUSE repository only publishes s390x packages, so install
  # the distribution's packages instead.
  sudo zypper install -y docker docker-buildx docker-compose

  # Configure Docker group
  sudo groupadd docker 2>/dev/null || true
  sudo usermod -aG docker "$USER"
  docker_service enable start
}

install_nvidia_container_toolkit_opensuse() {
  log "Installing NVIDIA Container Toolkit for openSUSE..."

  curl -s -L https://nvidia.github.io/libnvidia-container/stable/rpm/nvidia-container-toolkit.repo |
    sudo tee /etc/zypp/repos.d/nvidia-container-toolkit.repo

  sudo zypper --gpg-auto-import-keys refresh
  sudo zypper install -y \
    "nvidia-container-toolkit-${NVIDIA_TOOLKIT_VERSION}" \
    "nvidia-container-toolkit-base-${NVIDIA_TOOLKIT_VERSION}" \
    "libnvidia-container-tools-${NVIDIA_TOOLKIT_VERSION}" \
    "libnvidia-container1-${NVIDIA_TOOLKIT_VERSION}"

  if [ "$INSTALL_DOCKER" = true ]; then
    sudo nvidia-ctk runtime configure --runtime=docker
    docker_service restart
  fi
}

install_nvidia_opensuse() {
  log "Installing NVIDIA CUDA toolkit for openSUSE..."

  sudo zypper addrepo --refresh \
    https://developer.download.nvidia.com/compute/cuda/repos/opensuse15/x86_64/cuda-opensuse15.repo || true
  sudo zypper --gpg-auto-import-keys refresh
  sudo zypper install -y "cuda-toolkit-${CUDA_TOOLKIT_VERSION}" nvtop

  install_nvidia_container_toolkit_opensuse
}

install_opensuse_packages() {
  log "Installing packages for openSUSE..."

  sudo zypper refresh
  if [ "$RUN_SYSTEM_UPGRADE" = true ]; then sudo zypper update -y; fi

  # shellcheck disable=SC2046
  sudo zypper install -y \
    bat btop gcc gcc-c++ make ctags curl fd ffmpeg gperftools \
    jq npm pciutils perl python3 python3-virtualenv ripgrep \
    stow tealdeer tidy tmux unzip \
    wget zip zsh $(gui_packages)

  if [ "$INSTALL_DOCKER" = true ]; then install_docker_opensuse; fi

  if nvidia_exists; then
    install_nvidia_opensuse
  fi
}

# =============================================================================
# Application Installation Functions
# =============================================================================

install_neovim() {
  if has_version /opt/nvim/bin/nvim "$NEOVIM_VERSION"; then
    log "Neovim ${NEOVIM_VERSION} is already installed"
    return
  fi
  log "Installing Neovim ${NEOVIM_VERSION}..."
  local nvim_dir="nvim-linux-${ARCH}"
  local nvim_archive="${nvim_dir}.tar.gz"
  download_and_verify \
    "https://github.com/neovim/neovim/releases/download/${NEOVIM_VERSION}/${nvim_archive}" \
    "$nvim_archive" "$(sha_for neovim)"
  sudo rm -rf /opt/nvim /opt/nvim-linux-x86_64 /opt/nvim-linux-arm64
  sudo tar -C /opt -xzf "$nvim_archive"
  sudo mv "/opt/${nvim_dir}" /opt/nvim
  rm "$nvim_archive"
}

install_miniconda() {
  local prefix="$HOME/.miniconda" conda_version="${MINICONDA_VERSION#*_}"
  conda_version="${conda_version%-*}"
  local update_flag=()
  if [ -x "$prefix/bin/conda" ]; then
    local installed
    installed="$("$prefix/bin/conda" --version 2>/dev/null | awk '{print $2}')"
    # Don't downgrade an install that was updated with 'conda update conda'.
    if [ -n "$installed" ] &&
      [ "$(printf '%s\n' "$conda_version" "$installed" | sort -V | head -n1)" = "$conda_version" ]; then
      log "Miniconda is already installed (conda ${installed})"
      return
    fi
    log "Updating Miniconda in ${prefix} to ${MINICONDA_VERSION}..."
    update_flag=(-u)
  else
    log "Installing Miniconda ${MINICONDA_VERSION}..."
  fi
  local conda_arch="$ARCH"
  [ "$ARCH" = arm64 ] && conda_arch=aarch64
  local installer="Miniconda3-${MINICONDA_VERSION}-Linux-${conda_arch}.sh"
  download_and_verify \
    "https://repo.anaconda.com/miniconda/${installer}" \
    "$installer" "$(sha_for miniconda)"
  bash "$installer" -b "${update_flag[@]}" -p "$prefix"
  rm "$installer"
}

install_uv() {
  if has_version "$HOME/.local/bin/uv" "$UV_VERSION"; then
    log "uv ${UV_VERSION} is already installed"
    return
  fi
  log "Installing uv ${UV_VERSION}..."
  local target="${RUST_ARCH}-unknown-linux-gnu"
  local archive="uv-${target}.tar.gz"
  download_and_verify \
    "https://github.com/astral-sh/uv/releases/download/${UV_VERSION}/${archive}" \
    "$archive" "$(sha_for uv)"
  tar -xzf "$archive"
  install "uv-${target}/uv" "uv-${target}/uvx" -D -t "$HOME/.local/bin"
  rm -rf "$archive" "uv-${target}"
}

install_tree_sitter() {
  local version="${TREE_SITTER_VERSION#v}"
  if has_version "$HOME/.local/bin/tree-sitter" "$version"; then
    log "tree-sitter ${TREE_SITTER_VERSION} is already installed"
    return
  fi
  log "Installing tree-sitter ${TREE_SITTER_VERSION}..."
  local ts_arch=x64
  [ "$ARCH" = arm64 ] && ts_arch=arm64
  local archive="tree-sitter-linux-${ts_arch}.gz"
  download_and_verify \
    "https://github.com/tree-sitter/tree-sitter/releases/download/${TREE_SITTER_VERSION}/${archive}" \
    "$archive" "$(sha_for tree-sitter)"
  gunzip -c "$archive" >tree-sitter
  install tree-sitter -D -t "$HOME/.local/bin"
  rm -f tree-sitter "$archive"
}

install_chrome() {
  # Chrome adds its own package repository, so system updates keep it current.
  if command_exists google-chrome-stable; then
    log "Google Chrome is already installed"
    return
  fi
  log "Installing Google Chrome..."
  [ "$DEB_ARCH" = amd64 ] || { log "Chrome is unavailable for $ARCH; skipping."; return; }
  if [[ "$ID" == "debian" || "$ID" == "ubuntu" || "$ID" == "linuxmint" || "${ID_LIKE:-}" == *"debian"* || "${ID_LIKE:-}" == *"ubuntu"* ]]; then
    local chrome_deb="google-chrome-stable_current_amd64.deb"
    curl --fail --location --retry 3 --retry-all-errors --output "$chrome_deb" "https://dl.google.com/linux/direct/${chrome_deb}"
    sudo apt install -y "./${chrome_deb}"
    rm "$chrome_deb"
  elif [[ "$ID" == "arch" || "$ID" == "manjaro" || "${ID_LIKE:-}" == *"arch"* ]]; then
    log "Google Chrome is not in the official Arch repositories; use an AUR helper."
  else
    local chrome_rpm="google-chrome-stable_current_x86_64.rpm"
    curl --fail --location --retry 3 --retry-all-errors --output "$chrome_rpm" "https://dl.google.com/linux/direct/${chrome_rpm}"
    if [[ "$ID" == opensuse-* || "${ID_LIKE:-}" == *"suse"* ]]; then
      sudo zypper install -y "./${chrome_rpm}"
    else
      sudo dnf install -y "./${chrome_rpm}"
    fi
    rm "$chrome_rpm"
  fi
}

install_fzf() {
  local version="${FZF_VERSION#v}"
  if has_version "$HOME/.local/bin/fzf" "$version"; then
    log "fzf ${FZF_VERSION} is already installed"
    return
  fi
  log "Installing fzf ${FZF_VERSION}..."
  local archive="fzf-${version}-linux_${FZF_ARCH}.tar.gz"
  download_and_verify \
    "https://github.com/junegunn/fzf/releases/download/${FZF_VERSION}/${archive}" \
    "$archive" "$(sha_for fzf)"
  tar xf "$archive" -C "$HOME/.local/bin"
  rm "$archive"
}

install_lazygit() {
  local version="${LAZYGIT_VERSION#v}"
  if has_version "$HOME/.local/bin/lazygit" "$version"; then
    log "Lazygit ${LAZYGIT_VERSION} is already installed"
    return
  fi
  log "Installing Lazygit ${LAZYGIT_VERSION}..."
  local archive="lazygit_${version}_linux_${ARCH}.tar.gz"
  download_and_verify \
    "https://github.com/jesseduffield/lazygit/releases/download/${LAZYGIT_VERSION}/${archive}" \
    "$archive" "$(sha_for lazygit)"
  tar xf "$archive" lazygit
  install lazygit -D -t "$HOME/.local/bin"
  rm -f lazygit "$archive"
}

install_zoxide() {
  local version="${ZOXIDE_VERSION#v}"
  if has_version "$HOME/.local/bin/zoxide" "$version"; then
    log "Zoxide ${ZOXIDE_VERSION} is already installed"
    return
  fi
  log "Installing Zoxide ${ZOXIDE_VERSION}..."
  local target="${RUST_ARCH}-unknown-linux-musl"
  local archive="zoxide-${version}-${target}.tar.gz"
  download_and_verify \
    "https://github.com/ajeetdsouza/zoxide/releases/download/${ZOXIDE_VERSION}/${archive}" \
    "$archive" "$(sha_for zoxide)"
  tar xf "$archive" zoxide
  install zoxide -D -t "$HOME/.local/bin"
  rm -f zoxide "$archive"
}

# =============================================================================
# Configuration Functions
# =============================================================================

setup_shell_environment() {
  log "Setting up shell environment..."

  # Install Prezto
  clone_pinned https://github.com/sorin-ionescu/prezto.git "${ZDOTDIR:-$HOME}/.zprezto" "$PREZTO_COMMIT" true

  # Install conda completion
  clone_pinned https://github.com/conda-incubator/conda-zsh-completion.git \
    "${ZDOTDIR:-$HOME}/.zprezto/contrib/conda-zsh-completion" "$CONDA_ZSH_COMPLETION_COMMIT"

  # Change default shell to zsh
  local zsh_path
  zsh_path="$(command -v zsh || true)"
  if [ -n "$zsh_path" ] && [ "$SHELL" != "$zsh_path" ]; then
    chsh -s "$zsh_path" || log "Could not change shell to zsh automatically; run 'chsh -s $zsh_path' manually"
  fi
}

backup_path() {
  local path="$1" backup
  backup="${path}.bak.$(date +%Y%m%d%H%M%S)"
  mv "$path" "$backup"
  log "Backed up existing $path to $backup"
}

in_dotfiles() {
  local resolved
  resolved="$(readlink -f "$1")"
  [[ "$resolved" == "$DOTFILES_DIR_REAL" || "$resolved" == "$DOTFILES_DIR_REAL"/* ]]
}

# Stow aborts when anything other than its own link occupies a target, so
# clear the way for every file in the given packages. Targets with the same
# content as the repository copy are removed; anything else is backed up.
# Nothing that resolves into this repository is ever removed or moved, other
# than symlinks themselves.
resolve_stow_conflicts() {
  local package file relative target parent dir
  DOTFILES_DIR_REAL="$(readlink -f "$DOTFILES_DIR")"

  # Stow cannot link into directories reached through a foreign symlink, and
  # moving such a link aside could break the user's layout, so stop first.
  for package in "$@"; do
    while IFS= read -r -d '' dir; do
      target="$HOME/${dir#"$DOTFILES_DIR/$package/"}"
      if [ -L "$target" ] && [ -d "$target" ] && ! in_dotfiles "$target"; then
        error "$target is a symlink to $(readlink -f "$target"); stow cannot link into it. Replace it with a real directory and re-run."
      fi
    done < <(find "$DOTFILES_DIR/$package" -mindepth 1 -type d -print0)
  done

  for package in "$@"; do
    while IFS= read -r -d '' file; do
      relative="${file#"$DOTFILES_DIR/$package/"}"
      target="$HOME/$relative"

      parent="$HOME"
      while [[ "$relative" == */* ]]; do
        parent="$parent/${relative%%/*}"
        relative="${relative#*/}"
        if [ -L "$parent" ] && in_dotfiles "$parent"; then
          # A directory link into this repository, e.g. from stowing without
          # --no-folding. Remove only the link; stow recreates the directory.
          rm -f "$parent"
          log "Removed directory link $parent so it can be stowed without folding"
        elif { [ -e "$parent" ] || [ -L "$parent" ]; } && [ ! -d "$parent" ]; then
          # A non-directory where a directory is needed, e.g. a file at ~/.config
          backup_path "$parent"
        fi
      done

      if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        continue
      elif [ "$(readlink -f "$target")" = "$(readlink -f "$file")" ]; then
        # Stow only owns relative links; replace an absolute link so it can.
        if [ -L "$target" ] && [[ "$(readlink "$target")" == /* ]]; then rm -f "$target"; fi
      elif [ -L "$target" ]; then
        # Foreign or broken link: only the link itself is touched.
        if cmp -s "$file" "$target"; then rm -f "$target"; else backup_path "$target"; fi
      elif in_dotfiles "$target"; then
        error "Refusing to modify $target: it resolves into $DOTFILES_DIR_REAL"
      elif [ ! -d "$target" ] && cmp -s "$file" "$target"; then
        rm -f "$target"
      else
        backup_path "$target"
      fi
    done < <(find "$DOTFILES_DIR/$package" -type f -print0)
  done
}

setup_dotfiles() {
  log "Setting up dotfiles..."
  local packages=(bash conda git nvim opencode podman prettier tmux zsh)
  if [ "$HEADLESS" = false ]; then packages+=(fonts); fi
  resolve_stow_conflicts "${packages[@]}"
  # --restow also prunes links to files that were removed from this repository
  # Stow 2.3.1 (Debian 12) prints spurious "BUG in find_stowed_path?" warnings
  # for unrelated absolute links in the target, such as ChromeOS's ~/MyFiles.
  stow --restow --no-folding -d "$DOTFILES_DIR" -t "$HOME" "${packages[@]}" \
    2> >(grep -v '^BUG in find_stowed_path?' >&2)
}

setup_tmux() {
  log "Setting up Tmux..."

  clone_pinned https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm "$TPM_COMMIT"
}

setup_fonts() {
  log "Setting up fonts..."

  # Load user fonts
  fc-cache -fv

  # Install the version-matched Nerd Font symbol configuration.
  local symbols_config="10-nerd-font-symbols.conf"
  download_and_verify \
    "https://raw.githubusercontent.com/ryanoasis/nerd-fonts/${NERD_FONTS_VERSION}/${symbols_config}" \
    "$symbols_config" "$(sha_for nerd-fonts-config)"
  sudo install -m 0644 "$symbols_config" /usr/share/fontconfig/conf.avail/
  rm "$symbols_config"

  sudo ln -sf /usr/share/fontconfig/conf.avail/10-nerd-font-symbols.conf \
    /etc/fonts/conf.d/10-nerd-font-symbols.conf

  local nerd_fonts_zip="NerdFontsSymbolsOnly.zip"
  download_and_verify \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/${NERD_FONTS_VERSION}/${nerd_fonts_zip}" \
    "$nerd_fonts_zip" "$(sha_for nerd-fonts)"
  sudo mkdir -p /usr/share/fonts/nerdfonts
  sudo unzip -o -q "${nerd_fonts_zip}" -d /usr/share/fonts/nerdfonts/
  rm -f "${nerd_fonts_zip}"
  sudo fc-cache -f -v
}

setup_docker_completion() {
  log "Setting up Docker completion..."

  mkdir -p ~/.docker/completions
  if command_exists docker; then
    docker completion zsh >~/.docker/completions/_docker
  fi
}

setup_systemd() {
  log "Setting up systemd user services..."
  # Enable linger to support user-scoped systemd services
  if has_systemd; then
    loginctl enable-linger "$USER"
  else
    log "systemd is not running; skipping linger for user services"
  fi
}

setup_wsl_config() {
  log "Configuring WSL-specific settings..."

  # Configure WSL settings
  sudo touch /etc/wsl.conf
  if ! grep -q "\[interop\]" /etc/wsl.conf; then
    echo -e "\n[interop]\nappendWindowsPath = false\n" | sudo tee -a /etc/wsl.conf
  fi
  if [ "$CONFIGURE_WSL_DNS" = true ] && ! grep -q "\[network\]" /etc/wsl.conf; then
    echo -e "\n[network]\ngenerateResolvConf = false\n" | sudo tee -a /etc/wsl.conf
  fi

  # Replacing resolv.conf is disruptive, so it is explicitly opt-in.
  if [ "$CONFIGURE_WSL_DNS" = true ] && [ -L /etc/resolv.conf ]; then
    sudo unlink /etc/resolv.conf 2>/dev/null || true
    echo "nameserver 8.8.8.8" | sudo tee /etc/resolv.conf
    sudo chattr +i /etc/resolv.conf
  fi

  # Link Windows cmd.exe
  if [ ! -e "$HOME/.local/bin/cmd.exe" ] && [ ! -L "$HOME/.local/bin/cmd.exe" ]; then
    mkdir -p "$HOME/.local/bin"
    ln -s /mnt/c/WINDOWS/system32/cmd.exe "$HOME/.local/bin/cmd.exe"
  fi
}

setup_npm() {
  log "Configuring npm..."
  npm config set prefix ~/.local
}

# =============================================================================
# Main Installation Flow
# =============================================================================

main() {
  parse_args "$@"
  configure_architecture
  log "Starting development environment setup..."

  # shellcheck source=/dev/null
  if [ -f /etc/os-release ]; then . /etc/os-release; fi
  detect_environment
  if [ "$HEADLESS" = true ]; then INSTALL_CHROME=false; fi
  if [ "$DRY_RUN" = true ]; then print_dry_run; return; fi

  log "Detected ${ENVIRONMENT} environment ($([ "$HEADLESS" = true ] && echo headless || echo desktop))"
  if [ "$CONFIGURE_WSL_DNS" = true ] && [ "$ENVIRONMENT" != wsl ]; then
    log "Ignoring --configure-wsl-dns: not running under WSL"
  fi
  if [ "$NVIDIA_STATUS" = no-driver ]; then
    log "NVIDIA GPU detected but no working driver (nvidia-smi); skipping CUDA. Install your distribution's NVIDIA driver and re-run to add CUDA."
  fi

  # Detect and install packages for the current distribution
  if [ -f /etc/os-release ]; then
    # shellcheck source=/dev/null
    . /etc/os-release
    case "$ID" in
    "debian")
      install_debian_packages
      ;;
    "linuxmint")
      install_debian_packages
      ;;
    "ubuntu")
      install_ubuntu_packages
      ;;
    "fedora")
      install_fedora_packages
      ;;
    "arch")
      install_arch_packages
      ;;
    "manjaro")
      install_arch_packages
      ;;
    "opensuse-tumbleweed" | "opensuse-leap" | "opensuse-microos")
      install_opensuse_packages
      ;;
    *)
      # Fallback: use ID_LIKE to detect the distribution family
      if [[ "${ID_LIKE:-}" == *"ubuntu"* || "$ID_LIKE" == *"debian"* ]]; then
        log "Detected Debian/Ubuntu-based distribution ($ID), installing compatible packages..."
        install_debian_packages
      elif [[ "${ID_LIKE:-}" == *"fedora"* || "$ID_LIKE" == *"rhel"* ]]; then
        log "Detected Fedora/RHEL-based distribution ($ID), installing compatible packages..."
        install_fedora_packages
      elif [[ "${ID_LIKE:-}" == *"arch"* ]]; then
        log "Detected Arch-based distribution ($ID), installing compatible packages..."
        install_arch_packages
      elif [[ "${ID_LIKE:-}" == *"opensuse"* || "$ID_LIKE" == *"suse"* ]]; then
        log "Detected openSUSE-based distribution ($ID), installing compatible packages..."
        install_opensuse_packages
      else
        error "Distribution $ID not supported. Supported: debian, ubuntu, fedora, arch, opensuse-tumbleweed, opensuse-leap and their derivatives"
      fi
      ;;
    esac
  else
    error "/etc/os-release not found. Cannot determine distribution."
  fi

  # Create local bin directory
  mkdir -p "$HOME/.local/bin"

  # Change to home directory for installations
  pushd "$HOME" || error "Cannot change to home directory"

  # Install applications
  install_neovim
  install_miniconda
  install_uv
  if [ "$INSTALL_CHROME" = true ]; then install_chrome; fi
  install_fzf
  install_lazygit
  install_zoxide
  if [ "$INSTALL_TREE_SITTER_RELEASE" = true ]; then install_tree_sitter; fi

  # Return to original directory
  popd || true

  # Setup configurations
  setup_shell_environment
  setup_dotfiles
  setup_tmux
  if [ "$HEADLESS" = false ]; then setup_fonts; fi
  if [ "$INSTALL_DOCKER" = true ]; then setup_docker_completion; fi
  setup_systemd

  # WSL-specific configuration
  if [ "$ENVIRONMENT" = wsl ]; then
    setup_wsl_config
  fi

  # Final configurations
  setup_npm

  log "Setup completed successfully!"
  log "Please restart your terminal or run 'exec zsh' to use the new shell configuration."

  # Start zsh if not already running
  if [ "$0" != "zsh" ]; then
    exec zsh
  fi
}

# =============================================================================
# Script Entry Point
# =============================================================================

# Only run main if script is executed directly (not sourced)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  main "$@"
fi
