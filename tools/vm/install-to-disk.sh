#!/usr/bin/env bash
set -euo pipefail

cd "$HOME/zarya-build"
exec >install-to-disk.log 2>&1

target=/dev/sdb
echo "[$(date -Is)] checking target $target"
if [ ! -b "$target" ]; then
    echo "Target block device $target not found."
    exit 1
fi

size_bytes="$(lsblk -bndo SIZE "$target" | head -1)"
echo "Target size: $size_bytes bytes"
if [ "$size_bytes" -lt 20000000000 ] || [ "$size_bytes" -gt 30000000000 ]; then
    echo "Unexpected target size; refusing to write."
    exit 1
fi

if lsblk -nro MOUNTPOINT "$target" | grep -q '[^[:space:]]'; then
    echo "Target or one of its partitions is mounted; refusing to write."
    exit 1
fi

cp -f "$HOME/.ssh/authorized_keys" "$HOME/zarya-build/authorized_keys"
chmod 644 "$HOME/zarya-build/authorized_keys"

sudo -n podman image exists localhost/zarya-os:0.1-dev
echo "[$(date -Is)] installing localhost/zarya-os:0.1-dev to $target"
sudo -n podman run --rm --privileged --pid=host --ipc=host \
    --security-opt label=type:unconfined_t \
    -v /dev:/dev \
    -v /var/lib/containers:/var/lib/containers \
    -v "$HOME/zarya-build:/output:z" \
    localhost/zarya-os:0.1-dev bootc install to-disk \
    --generic-image \
    --filesystem xfs \
    --root-ssh-authorized-keys /output/authorized_keys \
    --wipe "$target"

echo "[$(date -Is)] install finished"
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS "$target"
