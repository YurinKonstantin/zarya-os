#!/usr/bin/env bash
set -euo pipefail

cd "$HOME/zarya-build"
exec >build-image.log 2>&1

echo "[$(date -Is)] building localhost/zarya-os:0.1-dev"
sudo -n podman build -t localhost/zarya-os:0.1-dev -f image/Containerfile image
echo "[$(date -Is)] build complete"
sudo -n podman image inspect localhost/zarya-os:0.1-dev --format '{{.Id}} {{.Size}}'
echo "=== os-release ==="
sudo -n podman run --rm localhost/zarya-os:0.1-dev cat /usr/lib/os-release
echo "=== bootc ==="
sudo -n podman run --rm localhost/zarya-os:0.1-dev bootc --version
