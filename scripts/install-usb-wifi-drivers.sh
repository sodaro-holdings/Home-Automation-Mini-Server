#!/usr/bin/env bash
# ==============================================================================
# install-usb-wifi-drivers.sh — Build & install out-of-tree USB Wi-Fi DKMS drivers
# Most Intel, Mediatek (MT7612U/MT7921AU), and Atheros USB Wi-Fi dongles work
# natively on Ubuntu 24.04 HWE. Use this script for Realtek chipsets (88x2bu,
# 8821au, 8812au) sourced directly from maintained GitHub repositories.
# ==============================================================================
set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run as root: sudo bash $0 [88x2bu|8821au|8812au|auto]"
  exit 1
fi

CHOICE="${1:-auto}"
BUILD_DIR="/usr/local/src/usb-wifi-drivers"
mkdir -p "${BUILD_DIR}"

apt-get update -y
apt-get install -y dkms build-essential bc "linux-headers-$(uname -r)" git rfkill

install_repo() {
  local name="$1"
  local url="$2"
  local dest="${BUILD_DIR}/${name}"
  echo "[Wi-Fi] Installing ${name} from ${url}..."
  if [[ -d "${dest}" ]]; then
    git -C "${dest}" pull --ff-only || true
  else
    git clone --depth=1 "${url}" "${dest}"
  fi
  cd "${dest}"
  if [[ -f ./install-driver.sh ]]; then
    ./install-driver.sh NoPrompt
  elif [[ -f ./dkms-install.sh ]]; then
    bash ./dkms-install.sh
  else
    make -j"$(nproc)" && make install
  fi
}

if [[ "${CHOICE}" == "auto" ]]; then
  USB_LIST="$(lsusb || true)"
  MATCHED=0
  if echo "${USB_LIST}" | grep -qiE "0bda:(b812|b82c)|2357:012d|2357:0138"; then
    install_repo "88x2bu-20210702" "https://github.com/morrownr/88x2bu-20210702.git"
    MATCHED=1
  fi
  if echo "${USB_LIST}" | grep -qiE "0bda:(a811|0811|c811|b811)"; then
    install_repo "8821au-20210708" "https://github.com/morrownr/8821au-20210708.git"
    MATCHED=1
  fi
  if echo "${USB_LIST}" | grep -qiE "0bda:(8812|881a|881b)|2357:0101|2357:0103"; then
    install_repo "rtl8812au" "https://github.com/aircrack-ng/rtl8812au.git"
    MATCHED=1
  fi
  if [[ "${MATCHED}" -eq 0 ]]; then
    echo "No out-of-tree Realtek USB Wi-Fi dongle detected via lsusb."
    echo "Your adapter is likely already supported in-kernel (Intel/Mediatek/Atheros)."
    echo "To force-install a specific driver, pass one of: 88x2bu | 8821au | 8812au"
  fi
else
  case "${CHOICE}" in
    88x2bu) install_repo "88x2bu-20210702" "https://github.com/morrownr/88x2bu-20210702.git" ;;
    8821au) install_repo "8821au-20210708" "https://github.com/morrownr/8821au-20210708.git" ;;
    8812au) install_repo "rtl8812au" "https://github.com/aircrack-ng/rtl8812au.git" ;;
    *)
      echo "Unknown driver '${CHOICE}'. Valid options: auto, 88x2bu, 8821au, 8812au"
      exit 1
      ;;
  esac
fi

rfkill unblock wifi || true
echo "[Wi-Fi] Done. Configure Wi-Fi via Cockpit (https://$(hostname).local:9090 -> Networking) or 'sudo nmtui'."
