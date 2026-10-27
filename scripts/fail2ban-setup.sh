#!/usr/bin/env bash
# fail2ban-setup.sh — fail2ban for a Client Hub VPS (sshd jail only)
#
# Usage (as root on the VPS):
#   bash scripts/fail2ban-setup.sh
# or from a workstation:
#   ssh root@<vps> 'bash -s' < scripts/fail2ban-setup.sh
#
# Idempotent — safe to re-run. install.sh calls it after the firewall.
#
# Brad's never-ban allowlist is written FIRST, before the package is
# installed, so no jail ever runs without it (global CLAUDE.md rule):
#   - atlprocessfast.dyndns.org (home) and processfast.dyndns.org
#     (office), resolved HERE through public resolvers. The hostnames
#     go in too, because fail2ban re-resolves them and so follows DDNS
#     changes.
#   - 98.94.193.191 = cloud-cybertron (Brad's AWS workstation, a fixed
#     Elastic IP). If its address changes, update STATIC_ALLOW_IPS here
#     and re-run this script on every VPS.
#
# Only the sshd jail is enabled, and it bans port 22 only. There is no
# web jail on purpose: the consumer sites' droplets post leads to this
# API, and a web jail that banned one would drop leads silently.

set -euo pipefail

DDNS_HOSTS=("atlprocessfast.dyndns.org" "processfast.dyndns.org")
STATIC_ALLOW_IPS=("98.94.193.191")   # cloud-cybertron

log()  { echo "[client-hub] $*"; }
fail() { echo "[client-hub] FATAL: $*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || fail "run as root"

export DEBIAN_FRONTEND=noninteractive
if ! command -v dig >/dev/null; then
    apt-get install -y -qq dnsutils >/dev/null
fi

# A public resolver, never the local one: split-horizon DNS can answer
# with a LAN address, which would leave the real WAN address unprotected.
resolve_public() {
    local host="$1" r ip
    for r in 1.1.1.1 8.8.8.8 1.0.0.1; do
        ip=$(dig +short +time=3 +tries=1 "@$r" "$host" A 2>/dev/null \
             | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | tail -n1) || true
        [[ -z "$ip" ]] && continue
        if [[ "$ip" =~ ^(10\.|127\.|172\.(1[6-9]|2[0-9]|3[01])\.|192\.168\.|169\.254\.|0\.) ]]; then
            continue
        fi
        echo "$ip"
        return 0
    done
    return 1
}

log "fail2ban allowlist first (resolved on this VPS)..."
ALLOW_IPS=()
for h in "${DDNS_HOSTS[@]}"; do
    ip=$(resolve_public "$h") \
        || fail "could not resolve $h to a public IP — refusing to set up fail2ban"
    ALLOW_IPS+=("$ip")
    log "  $h -> $ip"
done

install -d /etc/fail2ban/jail.d
cat > /etc/fail2ban/jail.local <<EOF
# Written by scripts/fail2ban-setup.sh (Client Hub) on $(date -u +%Y-%m-%dT%H:%MZ)
# Brad's addresses must NEVER be banned:
#   atlprocessfast.dyndns.org = home, processfast.dyndns.org = office.
#     Dynamic: the resolved IPs are valid right now, and fail2ban
#     re-resolves the hostnames, so the allowlist follows DDNS changes.
#   ${STATIC_ALLOW_IPS[*]} = cloud-cybertron (Brad's AWS workstation, Elastic IP).
#     If its address changes, replace it here and in the script.
[DEFAULT]
ignoreip = 127.0.0.1/8 ::1 ${ALLOW_IPS[*]} ${DDNS_HOSTS[*]} ${STATIC_ALLOW_IPS[*]}
EOF

# A .local file in jail.d is read after the package's defaults-debian.conf
# (backend = systemd, banaction = nftables), so these values win.
cat > /etc/fail2ban/jail.d/client-hub.local <<'EOF'
# Client Hub: sshd only, banning port 22 only. Written by
# scripts/fail2ban-setup.sh.
[sshd]
enabled  = true
maxretry = 3
findtime = 1d
bantime  = 1d
EOF

if ! dpkg -s fail2ban >/dev/null 2>&1; then
    log "Installing fail2ban..."
    apt-get update -qq
    apt-get install -y -qq fail2ban >/dev/null
fi
systemctl enable fail2ban >/dev/null 2>&1
systemctl restart fail2ban

for _ in 1 2 3 4 5 6 7 8 9 10; do
    fail2ban-client ping >/dev/null 2>&1 && break
    sleep 1
done
fail2ban-client ping >/dev/null 2>&1 || fail "fail2ban did not start"

JAILS=$(fail2ban-client status | sed -n 's/.*Jail list:\s*//p' | tr -d ' ' | tr ',' ' ')
[[ -n "$JAILS" ]] || fail "fail2ban is running with no jails"
for jail in $JAILS; do
    ignored=$(fail2ban-client get "$jail" ignoreip)
    for need in "${ALLOW_IPS[@]}" "${DDNS_HOSTS[@]}" "${STATIC_ALLOW_IPS[@]}"; do
        if ! grep -qwF -- "$need" <<<"$ignored"; then
            systemctl stop fail2ban
            fail "$jail ignoreip lacks $need — fail2ban stopped"
        fi
    done
    log "  $jail ignoreip: $(tr '\n' ' ' <<<"$ignored")"
done
log "fail2ban ready (jails: $JAILS)"
