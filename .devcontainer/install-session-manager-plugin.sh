#!/usr/bin/env bash
set -euo pipefail

if command -v session-manager-plugin >/dev/null 2>&1; then
  echo "session-manager-plugin is already installed"
  exit 0
fi

case "$(dpkg --print-architecture)" in
  amd64) platform="ubuntu_64bit" ;;
  arm64) platform="ubuntu_arm64" ;;
  *) echo "unsupported architecture" >&2; exit 1 ;;
esac

tmp="$(mktemp --suffix=.deb)"
curl -fsSL "https://s3.amazonaws.com/session-manager-downloads/plugin/latest/${platform}/session-manager-plugin.deb" -o "${tmp}"
sudo dpkg -i "${tmp}"
rm -f "${tmp}"