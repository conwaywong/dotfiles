export JAVA_HOME=/opt/java/jdk-current

export PATH="$PATH:/opt/nvim/bin"
export PATH="$HOME/.local/bin:$JAVA_HOME/bin:/opt/maven/current/bin:$PATH"

# See https://github.com/sbt/sbt/issues/8154#issuecomment-3012557515
# (N) makes the glob expand to nothing instead of erroring when not on WSL
wsl_interop=(/proc/sys/fs/binfmt_misc/WSLInterop*(N))
if (( ${#wsl_interop} )); then
  export XDG_RUNTIME_DIR=/mnt/wslg/runtime-dir
  export BROWSER='/mnt/c/Windows/explorer.exe'
fi
unset wsl_interop

# Load secrets from the encrypted files-sync checkout. Source every .env
# file in sorted order; skip git-crypt-locked files instead of exporting
# ciphertext, which starts with "GITCRYPT".
_files_sync_secrets=$HOME/.local/share/files-sync/repo/secrets
if [[ -d $_files_sync_secrets ]]; then
  set -a
  for _files_sync_env in "$_files_sync_secrets"/**/*.env(N-.); do
    if ! head -c 9 "$_files_sync_env" 2>/dev/null | grep -aq GITCRYPT; then
      source "$_files_sync_env"
    fi
  done
  set +a
  unset _files_sync_env
fi
unset _files_sync_secrets

# Add additional environment vars
if [ -f $HOME/.zshenv_ext ]; then
  source $HOME/.zshenv_ext
fi

# Prevent duplicate PATH entries in nested shells.
typeset -gU path
