#!/usr/bin/env bash
set -euo pipefail

mnt=/mnt/zarya-root
if ! mountpoint -q "$mnt"; then
    sudo -n mount /dev/sdb3 "$mnt"
fi

mapfile -t entries < <(find "$mnt/boot/loader/entries" -maxdepth 1 -type f -name '*.conf' | sort)
if [ "${#entries[@]}" -ne 1 ]; then
    echo "Expected exactly one BLS entry, found ${#entries[@]}."
    exit 1
fi

entry="${entries[0]}"
echo "BLS entry: $entry"
sudo -n sed -i -e '/^options /{/systemd\.wants=sshd\.service/! s/$/ systemd.wants=sshd.service/;}' "$entry"
grep '^options ' "$entry"

sync
sudo -n umount "$mnt"
echo "Test boot entry patched: sshd is started by the systemd.wants kernel argument."
