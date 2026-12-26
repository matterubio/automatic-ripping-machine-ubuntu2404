#!/bin/bash
set -euo pipefail

export ARM_UID="${ARM_UID:-1050}"
export ARM_GID="${ARM_GID:-1050}"
export TZ="${TZ:-America/Indiana/Indianapolis}"
export LIBVA_DRIVER_NAME="${LIBVA_DRIVER_NAME:-iHD}"

getent group arm >/dev/null || groupadd -g "$ARM_GID" arm
if ! id -u arm >/dev/null 2>&1; then
  useradd -u "$ARM_UID" -g "$ARM_GID" -m -s /bin/bash arm
fi

/opt/arm/scripts/docker/runit/arm_user_files_setup.sh
/opt/arm/scripts/docker/runit/start_udev.sh || true

chmod +x /opt/arm/arm/runui.py
exec setpriv --reuid="$ARM_UID" --regid="$ARM_GID" --init-groups /bin/python3 /opt/arm/arm/runui.py
