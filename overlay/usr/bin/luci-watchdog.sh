#!/bin/sh
# Boot-time dead-man gate for new firmware:
# if no LuCI/HTTP(S) access arrives within 5 minutes of boot, force a reboot.
# Once any inbound connection to local port 80/443 is seen, release the gate
# for this boot.  Uses conntrack (catches short requests) + /proc/net/tcp.
mkdir -p /dev
[ -e /dev/kmsg ] || mknod /dev/kmsg c 1 11 2>/dev/null
log() { echo "luci-watchdog: $*" > /dev/kmsg 2>/dev/null; }
START=$(cut -d. -f1 /proc/uptime 2>/dev/null)
[ -n "$START" ] || START=0
log "start uptime=$START (5min gate for LuCI/HTTP access)"

has_http_access() {
	# Live or lingering TCP socket on local port 80/443 (non-LISTEN state).
	if awk '$2 ~ /:(0050|01BB)$/ && $4 != "0A" { found=1 } END { exit !found }' \
		/proc/net/tcp /proc/net/tcp6 2>/dev/null; then
		return 0
	fi
	# Conntrack survives short HTTP requests (CLOSE/TIME_WAIT) for seconds.
	for ct in /proc/net/nf_conntrack /proc/net/ip_conntrack; do
		[ -r "$ct" ] || continue
		for ip in $(ip -o addr show 2>/dev/null | awk '$3 == "inet" || $3 == "inet6" { print $4 }' | cut -d/ -f1); do
			if grep -F "dst=$ip " "$ct" 2>/dev/null | grep -qE 'dport=(80|443)( |$)'; then
				return 0
			fi
		done
	done
	return 1
}

while :; do
	now=$(cut -d. -f1 /proc/uptime 2>/dev/null)
	[ -n "$now" ] || now=0
	if has_http_access; then
		log "LuCI/HTTP access detected at uptime=$now; gate released"
		exit 0
	fi
	if [ $((now - START)) -ge 300 ] || [ "$now" -ge 300 ]; then
		log "NO LuCI/HTTP access for 300s (uptime=$now) -> reboot"
		sync
		reboot -f
	fi
	sleep 1
done
