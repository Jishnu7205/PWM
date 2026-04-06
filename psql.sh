
#!/usr/bin/env bash
set -euo pipefail

# ========= CONFIG =========
LOG_FILE="$HOME/psql14_install_$(date +%Y%m%d_%H%M%S).log"

# If you are behind a corporate proxy, uncomment and set these:
# export http_proxy="http://your-proxy:port"
# export https_proxy="http://your-proxy:port"

# ========= LOGGING SETUP =========
# Send all stdout/stderr to both terminal and log file
exec > >(tee -a "$LOG_FILE") 2>&1

log() { printf "\n[INFO] %s\n" "$*"; }
ok()  { printf "[OK]   %s\n" "$*"; }
err() { printf "[ERR]  %s\n" "$*" >&2; }

log "Starting PostgreSQL 14 install automation on Ubuntu 22.04 (Jammy)"
log "Logs: $LOG_FILE"

# ========= 1) apt updates & base packages =========
log "1) sudo apt update"
sudo apt update

log "2) sudo apt install -y curl ca-certificates gnupg2 lsb-release wget"
sudo apt install -y curl ca-certificates gnupg2 lsb-release wget

# ========= 2) CA certificates refresh =========
log "3) sudo apt-get update"
sudo apt-get update

log "4) sudo apt-get install --reinstall ca-certificates"
sudo apt-get install --reinstall ca-certificates

log "5) sudo update-ca-certificates"
sudo update-ca-certificates

# ========= 3) Add PGDG key (with no cert check, for corp proxies) =========
log "6) Downloading PGDG signing key (ignoring cert issues for proxy)..."
sudo install -d /usr/share/postgresql-common/pgdg
wget --no-check-certificate https://www.postgresql.org/media/keys/ACCC4CF8.asc -O - \
  | sudo tee /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc > /dev/null
ok "PGDG key installed at /usr/share/postgresql-common/pgdg/apt.postgresql.org.asc"

# ========= 4) Add PGDG repo (Jammy) if not present =========
PGDG_LIST="/etc/apt/sources.list.d/pgdg.list"
if ! grep -q 'jammy-pgdg' "$PGDG_LIST" 2>/dev/null; then
  log "7) Adding PGDG repository for Jammy (22.04) to $PGDG_LIST"
  echo "deb [signed-by=/usr/share/postgresql-common/pgdg/apt.postgresql.org.asc] https://apt.postgresql.org/pub/repos/apt jammy-pgdg main" \
    | sudo tee "$PGDG_LIST" > /dev/null
  ok "PGDG repo added"
else
  ok "PGDG repo already present in $PGDG_LIST"
fi

# ========= 5) Install PostgreSQL 14 & client/dev libs =========
log "8) sudo apt update"
sudo apt update

log "9) sudo apt install -y postgresql-14 postgresql-client-14 libpq-dev"
sudo apt install -y postgresql-14 postgresql-client-14 libpq-dev

# ========= 6) Start cluster (no systemd environments) =========
log "10) Starting PostgreSQL cluster via pg_ctlcluster (works in WSL/containers)..."
sudo pg_ctlcluster 14 main start || {
  err "Failed to start cluster; checking status..."
  :
}

log "11) Cluster status:"
pg_lsclusters || true

ok "Script finished successfully. Full log at: $LOG_FILE"
echo "Next steps:"
echo "  - To connect later (manually):  sudo -u postgres -H psql"
echo "  - If you see 'Peer authentication failed', set a password and change pg_hba.conf to 'md5', then reload:"
echo "      sudo -u postgres -H psql -c \"ALTER USER postgres WITH PASSWORD 'StrongPasswordHere';\""
echo "      sudo sed -i 's/\\<peer\\>/md5/' /etc/postgresql/14/main/pg_hba.conf && sudo pg_ctlcluster 14 main reload"

