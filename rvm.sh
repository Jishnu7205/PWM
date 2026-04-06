
#!/usr/bin/env bash
# Install Ruby 2.3.1 via RVM on Ubuntu 22.04 (Jammy) using bionic OpenSSL 1.0.
# Run as a regular user (NOT sudo). The script uses sudo internally for system operations.
# Non-interactive, idempotent; sources RVM for the current shell, adds to rc file, and can optionally auto-reload the terminal.

set -euo pipefail

# =========================
# Config
# =========================
export DEBIAN_FRONTEND=noninteractive
RUBY_VERSION="2.3.1"
BIONIC_LINE='deb http://security.ubuntu.com/ubuntu bionic-security main'
SOURCES_FILE="/etc/apt/sources.list"
UBUNTU_ARCHIVE_KEY="3B4FE6ACC0B21F32"  # Ubuntu Archive Automatic Signing Key (2012)
RVM_KEYS=(
  "409B6B1796C275462A1703113804BB82D39DC0E3"  # Michal Papis
  "7D2BAF1CF37B13E2069D6956105BD0E739499BDB"  # Piotr Kuczynski
)
REMOVE_BIONIC="false"                   # set to "true" to remove bionic-security after install
AUTO_RELOAD="${AUTO_RELOAD:-false}"     # set AUTO_RELOAD=true to exec a fresh login shell at end

# =========================
# Helpers
# =========================
log()  { printf "\n\033[1;32m[INFO]\033[0m %s\n" "$*"; }
warn() { printf "\n\033[1;33m[WARN]\033[0m %s\n" "$*"; }
err()  { printf "\n\033[1;31m[ERROR]\033[0m %s\n" "$*"; }
run()  { echo "+ $*"; eval "$*"; }

ensure_not_root() {
  if [[ $EUID -eq 0 ]]; then
    err "Run this script as a regular user (e.g., 'jishnu'), not with sudo."
    err "It will use 'sudo' internally for system operations."
    exit 1
  fi
}

sudo_prime() {
  # Prompt for sudo once up-front (non-interactive afterwards)
  if ! sudo -v; then
    err "Unable to acquire sudo credentials. Please ensure your user has sudo access."
    exit 1
  fi
}

detect_shell_and_rc() {
  local shell_name rc
  shell_name="$(basename "${SHELL:-/bin/bash}")"
  case "$shell_name" in
    bash) rc="$HOME/.bashrc" ;;
    zsh)  rc="$HOME/.zshrc"  ;;
    *)    rc="$HOME/.bashrc"; warn "Unknown shell '$shell_name'; defaulting to ~/.bashrc." ;;
  esac
  echo "$rc"
}

append_rvm_sourcing_line() {
  local rc_file="$1"
  local line='[[ -s "$HOME/.rvm/scripts/rvm" ]] && source "$HOME/.rvm/scripts/rvm"'
  if [[ -f "$rc_file" ]]; then
    if ! grep -qF "$line" "$rc_file"; then
      echo "$line" >> "$rc_file"
      log "Added RVM sourcing line to $rc_file"
    else
      warn "RVM sourcing line already present in $rc_file"
    fi
  else
    echo "$line" > "$rc_file"
    log "Created $rc_file and added RVM sourcing line"
  fi
}

source_rvm_disable_u() {
  # Temporarily disable nounset while sourcing AND running RVM commands.
  set +u
  if [[ -s "$HOME/.rvm/scripts/rvm" ]]; then
    # shellcheck disable=SC1091
    source "$HOME/.rvm/scripts/rvm"
  else
    err "RVM script not found at $HOME/.rvm/scripts/rvm"
    exit 1
  fi
  # Keep -u disabled while we run RVM commands in this function; re-enable after block.
}

reload_shell_login() {
  local shell_bin="${SHELL:-/bin/bash}"
  warn "Reloading the terminal by replacing the current shell with a login shell: ${shell_bin} -l"
  warn "This will end the script execution and start a fresh session."
  exec "$shell_bin" -l
}

# =========================
# Start
# =========================
ensure_not_root
sudo_prime

RC_FILE="$(detect_shell_and_rc)"

log "Refreshing APT index…"
run "sudo apt-get update -y"

log "Installing base tools and build dependencies…"
run "sudo apt-get install -y curl gnupg2 ca-certificates git autoconf automake bison libgdbm-dev libncurses5-dev libtool pkg-config libgmp-dev build-essential"

log "Reinstalling CA certificates (trust store refresh)…"
run "sudo apt-get install --reinstall -y ca-certificates"

# =========================
# Add bionic-security (for libssl1.0-dev)
# =========================
if ! grep -qF "$BIONIC_LINE" "$SOURCES_FILE"; then
  log "Adding bionic-security to ${SOURCES_FILE}…"
  echo "$BIONIC_LINE" | sudo tee -a "$SOURCES_FILE" >/dev/null
else
  warn "bionic-security already present in ${SOURCES_FILE} (skipping)."
fi

log "Importing Ubuntu Archive signing key (2012) for bionic…"
# Import to user keyring, then export to system trusted store
run "gpg --keyserver hkp://keyserver.ubuntu.com:80 --recv-keys ${UBUNTU_ARCHIVE_KEY} || true"
run "gpg --export ${UBUNTU_ARCHIVE_KEY} | sudo tee /etc/apt/trusted.gpg.d/ubuntu-bionic.gpg >/dev/null"

log "Updating APT indices (including bionic-security)…"
run "sudo apt-get update -y"

log "Installing libssl1.0-dev from bionic (will remove jammy libssl-dev/libcurl4-openssl-dev)…"
run "sudo apt-get install -y libssl1.0-dev/bionic"

# =========================
# Install RVM (keys + stable)
# =========================
log "Importing RVM GPG keys (keyserver with HTTPS fallback)…"
set +e
for key in "${RVM_KEYS[@]}"; do
  gpg2 --keyserver hkp://keyserver.ubuntu.com --recv-keys "$key"
done
if [[ $? -ne 0 ]]; then
  warn "Keyserver failed; importing keys via HTTPS fallback…"
  bash -lc 'curl -sSL https://rvm.io/mpapis.asc | gpg2 --import -'
  bash -lc 'curl -sSL https://rvm.io/pkuczynski.asc | gpg2 --import -'
fi
set -e

log "Installing RVM (stable)…"
run "bash -lc '\curl -sSL https://get.rvm.io | bash -s stable'"

# Ensure ownership of ~/.rvm is correct (just in case)
log "Ensuring ~/.rvm belongs to $USER…"
run "sudo chown -R \"$USER\":\"$USER\" \"$HOME/.rvm\" || true"

# Ensure the user's shell sources RVM automatically in future terminals
append_rvm_sourcing_line "$RC_FILE"

# =========================
# Install Ruby 2.3.1 via RVM (with -u disabled)
# =========================
log "Loading RVM and installing Ruby ${RUBY_VERSION} (temporarily disabling 'set -u')…"
source_rvm_disable_u
run "rvm install ${RUBY_VERSION}"
run "rvm --default use ${RUBY_VERSION}"
run "ruby -v"
run "which ruby"
# Re-enable nounset after completing RVM operations
set -u

# =========================
# Optional cleanup of bionic-security
# =========================
if [[ "${REMOVE_BIONIC}" == "true" ]]; then
  warn "Removing bionic-security entry and refreshing APT…"
  run "sudo sed -i '\|${BIONIC_LINE}|d' ${SOURCES_FILE}"
  run "sudo apt-get update -y"
  log "If you need current libssl-dev/libcurl4-openssl-dev again, reinstall with:"
  echo "  sudo apt-get install -y libssl-dev libcurl4-openssl-dev"
else
  warn "bionic-security entry kept to preserve ability to rebuild Ruby 2.3.x with OpenSSL 1.0."
fi

log "Done ✅ Ruby ${RUBY_VERSION} installed and set as default via RVM for user $USER."

if [[ "${AUTO_RELOAD}" == "true" ]]; then
  reload_shell_login
else
  echo "Open a NEW terminal (or manually run: 'source ~/.rvm/scripts/rvm') and verify with: ruby -v"
fi
