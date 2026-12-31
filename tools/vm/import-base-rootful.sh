#!/usr/bin/env bash
set -euo pipefail

log="$HOME/zarya-build/rootful-load.log"
exec >"$log" 2>&1

echo "[$(date -Is)] streaming Fedora Kinoite 45 from rootless to rootful podman storage"
podman save quay.io/fedora/fedora-kinoite:45 | sudo -n podman load
echo "[$(date -Is)] rootful image is ready"
sudo -n podman image inspect quay.io/fedora/fedora-kinoite:45 --format '{{.Id}} {{.Size}}'
