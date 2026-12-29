#!/usr/bin/env bash
# check-tls-timers.sh — alert Brad when a VPS's certificate timer has a problem
#
# Runs on cloud-cybertron, not on a VPS. For every host in deploy/vpses.txt
# it reads the state of client-hub-refresh-mariadb-tls (see
# refresh-mariadb-tls.sh) and sends one phone message, normal priority, if:
#   - the last run failed
#   - the timer is off, or hasn't run for MAX_AGE_HOURS
#   - the certificate file has under MIN_DAYS left
#   - the VPS can't be reached (3 tries, a minute apart)
#
# Usage:
#   ./scripts/check-tls-timers.sh               # check, alert on a problem
#   ./scripts/check-tls-timers.sh --dry-run     # check, only print the alert
#   ./scripts/check-tls-timers.sh --install     # daily systemd user timer
#   ./scripts/check-tls-timers.sh --print-authorized-key
#                                               # line for a VPS's
#                                               # /root/.ssh/authorized_keys
#
# It logs in with its own key (KEY). On the VPS that key is locked to one
# read-only command and to cloud-cybertron's address, so it can do nothing
# else. Exits 1 when there is a problem.
#   Log: journalctl --user -u client-hub-check-tls-timers

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOSTS_FILE="${HOSTS_FILE:-$SCRIPT_DIR/../deploy/vpses.txt}"
KEY="${KEY:-$HOME/.ssh/client-hub-check_ed25519}"
FROM_IP="98.94.193.191"   # cloud-cybertron's static address
MAX_AGE_HOURS="${MAX_AGE_HOURS:-36}"
MIN_DAYS="${MIN_DAYS:-14}"
RETRY_WAIT="${RETRY_WAIT:-60}"
SSH_BIN="${SSH_BIN:-ssh}"   # tests replace it
NOTIFY="${NOTIFY:-$HOME/.local/bin/agent-notify-hook.sh}"
UNIT="client-hub-refresh-mariadb-tls"
CHECK_UNIT="client-hub-check-tls-timers"

DRY_RUN=()
case "${1:-}" in
    "") ;;
    --dry-run) DRY_RUN=(--dry-run) ;;
    --print-authorized-key)
        printf 'restrict,from="%s",command="%s" %s\n' "$FROM_IP" \
            "systemctl show $UNIT.timer --timestamp=unix -p UnitFileState -p ActiveState -p LastTriggerUSec; systemctl show $UNIT.service --timestamp=unix -p Result -p ExecMainExitTimestamp; openssl x509 -noout -enddate -in /opt/client-hub/data/mariadb-tls/server.crt" \
            "$(cat "$KEY.pub")"
        exit 0 ;;
    --install)
        dir="$HOME/.config/systemd/user"
        mkdir -p "$dir"
        cat > "$dir/$CHECK_UNIT.service" <<UNITEOF
# Written by client-hub scripts/check-tls-timers.sh --install
[Unit]
Description=Client Hub: check the VPS certificate timers

[Service]
Type=oneshot
ExecStart=$SCRIPT_DIR/check-tls-timers.sh
TimeoutStartSec=15min
UNITEOF
        cat > "$dir/$CHECK_UNIT.timer" <<UNITEOF
# Written by client-hub scripts/check-tls-timers.sh --install
[Unit]
Description=Client Hub: daily check of the VPS certificate timers

[Timer]
OnCalendar=*-*-* 08:30:00
Persistent=true

[Install]
WantedBy=timers.target
UNITEOF
        systemctl --user daemon-reload && systemctl --user enable --now "$CHECK_UNIT.timer"
        exit ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
esac

now=$(date +%s)
problems=()

# Prints what is wrong with one VPS, or nothing.
check_host() {
    local out="" try ok=false
    for try in 1 2 3; do
        # IdentityAgent=none: only ever use the restricted key.
        if out=$("$SSH_BIN" -n -i "$KEY" -o IdentitiesOnly=yes -o IdentityAgent=none \
            -o BatchMode=yes -o ConnectTimeout=10 "root@$1" 2>/dev/null) \
            && [[ "$out" == *notAfter=* ]]; then ok=true; break; fi
        [[ $try -lt 3 ]] && sleep "$RETRY_WAIT"
    done
    if ! $ok; then echo "could not be checked (unreachable, or no usable answer)"; return; fi

    val() { sed -n "s/^$1=@\{0,1\}//p" <<<"$out" | head -1; }
    local last exited expiry days
    if [[ "$(val UnitFileState)" != enabled || "$(val ActiveState)" != active ]]; then
        echo "the timer is off"; return
    fi
    if [[ "$(val Result)" != success ]]; then
        echo "the last run failed"; return
    fi
    # The timer's own time survives a reboot; the service's covers a manual run.
    last=$(val LastTriggerUSec); exited=$(val ExecMainExitTimestamp)
    [[ "$last" =~ ^[0-9]+$ ]] || last=0
    [[ "$exited" =~ ^[0-9]+$ ]] || exited=0
    (( exited > last )) && last=$exited
    if (( now - last > MAX_AGE_HOURS * 3600 )); then
        echo "the timer has not run for over $MAX_AGE_HOURS hours"; return
    fi
    expiry=$(date -d "$(val notAfter)" +%s 2>/dev/null) || { echo "unreadable certificate date"; return; }
    days=$(( (expiry - now) / 86400 ))
    if (( days < MIN_DAYS )); then echo "the certificate has $days days left"; return; fi
    echo "[check-tls-timers] $1: ok, $days days left" >&2
}

hosts=0
while read -r host _; do
    [[ -z "$host" || "$host" == \#* ]] && continue
    hosts=$((hosts + 1))
    p=$(check_host "$host")
    [[ -n "$p" ]] && problems+=("$host: $p")
done < "$HOSTS_FILE"
(( hosts > 0 )) || problems+=("no hosts found in $HOSTS_FILE")

(( ${#problems[@]} == 0 )) && exit 0

msg="Client Hub database certificate: $(printf '%s. ' "${problems[@]}")Look with: journalctl -u $UNIT on that VPS."
echo "[check-tls-timers] PROBLEM: $msg" >&2
"$NOTIFY" --route attention --reason review --project client-hub \
    --session "$CHECK_UNIT" --kind tls-check --message "$msg" "${DRY_RUN[@]}"
exit 1
