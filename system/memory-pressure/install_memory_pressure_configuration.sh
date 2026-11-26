#!/usr/bin/env bash
# Installs the memory-pressure configuration under /etc and applies the parts
# that take effect without a reboot.
#
#   sudo ./install_memory_pressure_configuration.sh
set -euo pipefail

if [[ $EUID -ne 0 ]]; then
  echo "run as root: sudo $0" >&2
  exit 1
fi

source_directory="$(cd "$(dirname "$0")/etc" && pwd)"

configuration_file_names=(
  tmpfiles.d/mglru-working-set-protection.conf
  sysctl.d/90-zram-swap-tuning.conf
  systemd/zram-generator.conf
  systemd/system/docker-containers.slice
  docker/daemon.json
  uresourced.conf
)

for configuration_file_name in "${configuration_file_names[@]}"; do
  target_file="/etc/$configuration_file_name"

  if [[ -e "$target_file" ]] && ! cmp -s "$source_directory/$configuration_file_name" "$target_file"; then
    cp -a "$target_file" "$target_file.before-memory-pressure"
    echo "backup: $target_file.before-memory-pressure"
  fi

  install -D -m 0644 "$source_directory/$configuration_file_name" "$target_file"
  echo "installed: $target_file"
done

systemd-tmpfiles --create /etc/tmpfiles.d/mglru-working-set-protection.conf
sysctl --quiet --system
systemctl daemon-reload
systemctl restart uresourced.service

echo
echo "applied now: min_ttl_ms=$(cat /sys/kernel/mm/lru_gen/min_ttl_ms)," \
  "swappiness=$(sysctl -n vm.swappiness), uresourced MemoryMin=1G"
echo "pending: zram zstd at the next reboot;" \
  "docker-containers.slice after 'systemctl restart docker' (stops running containers)"
