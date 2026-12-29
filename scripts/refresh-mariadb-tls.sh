#!/usr/bin/env bash
# refresh-mariadb-tls.sh — keep MariaDB's copy of Caddy's certificate current
#
# setup-opsinsights-tls.sh gives MariaDB a COPY of the Let's Encrypt
# certificate that Caddy renews by itself. This script refreshes that copy
# after a renewal and loads it with FLUSH SSL: no restart, and open
# connections stay up. When nothing has changed it only checks.
#
# Usage (as root, on a VPS where setup-opsinsights-tls.sh has run):
#   ./scripts/refresh-mariadb-tls.sh             # check, refresh if needed
#   ./scripts/refresh-mariadb-tls.sh --install   # also install the daily
#                                                # systemd timer and run it
#
# The hostname comes from the certificate already in data/mariadb-tls/.
# A new pair is refused if the key doesn't match, it isn't for that hostname,
# or it isn't publicly trusted. If MariaDB doesn't serve it, the old pair
# goes back.
#
# Exits 1 on any failure, and also when the certificate being served has
# under MIN_DAYS left (Caddy renews with about 30 to go, so its renewal is
# failing). The unit then shows in `systemctl --failed`.
#   Log: journalctl -u client-hub-refresh-mariadb-tls
#
# Overrides, for testing: PROJECT_DIR, MARIADB_CONTAINER, CA_FILE, MIN_DAYS

set -euo pipefail
umask 077

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="${PROJECT_DIR:-$(dirname "$SCRIPT_DIR")}"
CONTAINER="${MARIADB_CONTAINER:-clienthub-mariadb}"
CA_FILE="${CA_FILE:-/etc/ssl/certs/ca-certificates.crt}"
MIN_DAYS="${MIN_DAYS:-14}"
UNIT="client-hub-refresh-mariadb-tls"
TLS_DIR="$PROJECT_DIR/data/mariadb-tls"
CADDY_CERTS="$PROJECT_DIR/data/caddy/caddy/certificates"

log()  { echo "[refresh-mariadb-tls] $*"; }
fail() { echo "[refresh-mariadb-tls] ERROR: $*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || fail "must run as root"

# ============================================================
# --install: systemd service + daily timer, then one run
# ============================================================
if [[ "${1:-}" == "--install" ]]; then
    [[ -f "$TLS_DIR/server.crt" ]] \
        || fail "$TLS_DIR/server.crt is missing; run setup-opsinsights-tls.sh first"
    umask 022
    cat > "/etc/systemd/system/$UNIT.service" <<UNITEOF
# Written by scripts/refresh-mariadb-tls.sh --install
[Unit]
Description=Client Hub: refresh MariaDB's copy of Caddy's certificate
After=docker.service network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=$PROJECT_DIR/scripts/refresh-mariadb-tls.sh
TimeoutStartSec=5min
UNITEOF
    cat > "/etc/systemd/system/$UNIT.timer" <<UNITEOF
# Written by scripts/refresh-mariadb-tls.sh --install
[Unit]
Description=Client Hub: daily MariaDB certificate refresh

[Timer]
OnCalendar=*-*-* 04:30:00
RandomizedDelaySec=30min
Persistent=true

[Install]
WantedBy=timers.target
UNITEOF
    systemctl daemon-reload
    systemctl enable --now "$UNIT.timer"
    systemctl start "$UNIT.service" \
        || fail "timer installed, but the first run failed: journalctl -u $UNIT"
    log "Timer installed; first run succeeded."
    exit 0
elif [[ $# -gt 0 ]]; then
    fail "unknown option: $1"
fi

# ============================================================
# Helpers
# ============================================================
[[ -f "$PROJECT_DIR/.env" ]] || fail "$PROJECT_DIR/.env is missing"
MYSQL_PWD="$(sed -n 's/^MARIADB_ROOT_PASSWORD=//p' "$PROJECT_DIR/.env" | tail -1)"
[[ -n "$MYSQL_PWD" ]] || fail "MARIADB_ROOT_PASSWORD not found in .env"
export MYSQL_PWD   # passed to docker by name, so it never shows in `ps`

# The client must connect even when the served certificate has expired.
db() {
    docker exec -e MYSQL_PWD "$CONTAINER" mariadb -uroot -N "$@" </dev/null
}
# Expiry of the certificate MariaDB is serving right now, as epoch seconds.
served_expiry() {
    local d
    d="$(db --ssl --disable-ssl-verify-server-cert \
        -e "SHOW STATUS LIKE 'Ssl_server_not_after'" | cut -f2)"
    [[ -n "$d" ]] && date -d "$d" +%s
}
file_expiry() {
    date -d "$(openssl x509 -in "$1" -noout -enddate | cut -d= -f2)" +%s
}

# After a reboot the timer can fire before MariaDB is up.
for _ in {1..24}; do
    db --skip-ssl -e "SELECT 1" >/dev/null 2>&1 && break
    sleep 5
done
db --skip-ssl -e "SELECT 1" >/dev/null || fail "cannot log in to $CONTAINER"

# ============================================================
# Find Caddy's certificate for the same hostname
# ============================================================
[[ -f "$TLS_DIR/server.crt" ]] || fail "$TLS_DIR/server.crt is missing"
HOST="$(openssl x509 -in "$TLS_DIR/server.crt" -noout -ext subjectAltName \
    | grep -o 'DNS:[^, ]*' | head -1 | cut -d: -f2)"
[[ -n "$HOST" ]] || fail "no hostname in $TLS_DIR/server.crt"

# Caddy keeps one directory per issuer; take the one that lasts longest.
SRC="" ; best=0
for crt in "$CADDY_CERTS"/*/"$HOST/$HOST.crt"; do
    [[ -f "$crt" ]] || continue
    e="$(file_expiry "$crt")"
    if (( e > best )); then best=$e; SRC="${crt%.crt}"; fi
done
[[ -n "$SRC" ]] || fail "Caddy has no certificate for $HOST"

# ============================================================
# Refresh, if needed
# ============================================================
if cmp -s "$SRC.crt" "$TLS_DIR/server.crt" \
    && cmp -s "$SRC.key" "$TLS_DIR/server.key" \
    && [[ "$(served_expiry)" == "$best" ]]; then
    log "Up to date: $HOST"
else
    WORK="$(mktemp -d)"
    trap 'rm -rf "$WORK"' EXIT
    # Work on a snapshot, so a renewal halfway through can't mix two pairs.
    cp "$SRC.crt" "$WORK/new.crt"
    cp "$SRC.key" "$WORK/new.key"
    cp "$TLS_DIR/server.crt" "$WORK/old.crt"
    cp "$TLS_DIR/server.key" "$WORK/old.key"

    [[ "$(openssl x509 -in "$WORK/new.crt" -noout -pubkey)" \
        == "$(openssl pkey -in "$WORK/new.key" -pubout)" ]] \
        || fail "Caddy's key does not match its certificate; nothing changed"
    openssl verify -CAfile "$CA_FILE" -untrusted "$WORK/new.crt" \
        -verify_hostname "$HOST" "$WORK/new.crt" >/dev/null \
        || fail "Caddy's certificate does not verify; nothing changed"

    # 999:999 is the mysql user inside the container.
    put() {
        install -o 999 -g 999 -m 600 "$WORK/$1.key" "$TLS_DIR/server.key"
        install -o 999 -g 999 -m 640 "$WORK/$1.crt" "$TLS_DIR/server.crt"
    }
    want="$(file_expiry "$WORK/new.crt")"
    if put new && db --skip-ssl -e "FLUSH SSL" \
        && [[ "$(served_expiry)" == "$want" ]]; then
        log "Refreshed: $HOST"
    else
        put old
        db --skip-ssl -e "FLUSH SSL" || true
        fail "MariaDB did not load the new certificate; the old pair is back"
    fi
fi

# ============================================================
# Is what MariaDB serves good for a while?
# ============================================================
expiry="$(served_expiry)" || fail "cannot read the certificate being served"
days=$(( (expiry - $(date +%s)) / 86400 ))
log "Serving a certificate valid until $(date -u -d "@$expiry" +%F) ($days days)"
(( days >= MIN_DAYS )) \
    || fail "under $MIN_DAYS days left; check Caddy's renewal: docker logs clienthub-caddy"
