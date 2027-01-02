#!/usr/bin/bash
# Zarya OS: required boot health check (A-01-04, A-01-09, G-05).
# Runs before boot-complete.target through greenboot. A non-zero exit marks
# this boot as failed; greenboot then reboots. GRUB boot counting selects the
# previous deployment after GREENBOOT_MAX_BOOT_ATTEMPTS failed boots.
set -u

fail=0

# Acceptance/debug trigger. Remove the marker (or do not pass the kernel
# argument) to boot normally. /etc belongs to the deployment, so a marker
# created in a bad deployment is reverted together with that deployment.
if [ -e /etc/zarya-health-test-fail ] || grep -qw 'zarya.health=fail' /proc/cmdline; then
    echo "Zarya OS health: forced failure (test trigger)"
    exit 1
fi

if [ ! -e /run/ostree-booted ]; then
    echo "Zarya OS health: /run/ostree-booted is missing"
    fail=1
fi

for path in /usr/lib/os-release /etc/zarya-release /etc/chrony.conf /var/home; do
    if [ ! -e "$path" ]; then
        echo "Zarya OS health: missing $path"
        fail=1
    fi
done

# /var holds /var/home and persistent system state; it must accept writes.
tmp="$(mktemp /var/tmp/zarya-health.XXXXXX 2>/dev/null)" || {
    echo "Zarya OS health: cannot create a file in /var/tmp"
    fail=1
    tmp=""
}
if [ -n "$tmp" ]; then
    rm -f "$tmp"
fi

# Base OS services that must be running after an update. NetworkManager is
# active even without a connection; chronyd is active without reachable NTP.
for unit in systemd-journald.service NetworkManager.service chronyd.service; do
    if ! systemctl is-active --quiet "$unit"; then
        echo "Zarya OS health: $unit is not active"
        fail=1
    fi
done

if [ "$fail" -ne 0 ]; then
    echo "Zarya OS health: FAILED"
    exit 1
fi

echo "Zarya OS health: OK"
exit 0
