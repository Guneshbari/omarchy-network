#!/usr/bin/env bash
set -euo pipefail
# Installs ONLY the create_ap script, in two verified steps:
#  1. fetch it from an immutable upstream commit and check the upstream SHA-256;
#  2. apply one fixed transformation that moves all of its runtime state from
#     world-writable /tmp to the root-only /run/create_ap, then check the SHA-256 of
#     the result. The root helper later refuses to run anything else.
# The linux-wifi-hotspot package is deliberately NOT used: it also installs
# wihotspot-gui and a Polkit policy that lets any active local user run create_ap /
# the GUI as root without a password.
UPSTREAM_COMMIT="63c2168626a0b13015913d52d5dbd5e1d91a7fb6"
UPSTREAM_SHA="6ff2bde71be2076781c2d7338bcef53d7a787b2c557230feba76113072911667"
PATCHED_SHA="71f675c926e70211f814154068f56189917a7e967ed7f3db8153cb67c17c5ea2"
URL="https://raw.githubusercontent.com/lakinduakash/linux-wifi-hotspot/${UPSTREAM_COMMIT}/src/scripts/create_ap"
DEST="/usr/local/bin/create_ap"

pkgs=$(pacman -Qq 2>/dev/null | grep -E '^linux-wifi-hotspot(-git|-bin)?$' || true)
if [[ -n "$pkgs" ]]; then
  echo
  echo "WARNING: the linux-wifi-hotspot package is installed ($(echo $pkgs))."
  echo "Its Polkit policy lets any active local user run /usr/bin/create_ap and"
  echo "/usr/bin/wihotspot-gui as root WITHOUT a password, and the GUI passes the"
  echo "SSID/password to a shell. This plugin does not need the package."
  read -r -p "Remove it now? [y/N] " ans || ans="n"
  if [[ "$ans" =~ ^[Yy]$ ]]; then
    sudo pacman -Rns --noconfirm $pkgs
  else
    echo "Left installed. Remove it later with: sudo pacman -Rns $pkgs"
  fi
fi

if [[ -f "$DEST" && ! -L "$DEST" && "$(stat -c %u "$DEST")" == "0" ]] && [[ "$(sha256sum "$DEST" | cut -d' ' -f1)" == "$PATCHED_SHA" ]]; then
  echo "create_ap is already installed and verified at $DEST."
  exit 0
fi

echo "==> Checking dependencies..."
missing=()
for p in hostapd dnsmasq iw iproute2 procps-ng util-linux; do
  pacman -Q "$p" >/dev/null 2>&1 || missing+=("$p")
done
command -v iptables >/dev/null 2>&1 || missing+=("iptables")
if (( ${#missing[@]} > 0 )); then
  sudo pacman -S --needed --noconfirm "${missing[@]}"
fi

BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/create-ap.XXXXXX")
chmod 700 "$BUILD_DIR"
trap 'rm -rf "$BUILD_DIR"' EXIT HUP INT QUIT TERM
echo "==> Fetching create_ap at pinned commit ${UPSTREAM_COMMIT}..."
curl -fsSL --proto '=https' --tlsv1.2 -o "$BUILD_DIR/create_ap" "$URL" || { echo "Download failed" >&2; exit 1; }
echo "==> Verifying upstream checksum..."
if [[ "$(sha256sum "$BUILD_DIR/create_ap" | cut -d' ' -f1)" != "$UPSTREAM_SHA" ]]; then
  echo "Error: upstream checksum mismatch, refusing to install." >&2
  exit 1
fi
echo "==> Moving create_ap's runtime state from /tmp to /run/create_ap..."
sed -e 's#/tmp/create_ap\.#/run/create_ap/create_ap.#g' \
    -e '/^COUNTER_LOCK_FILE=/i\
# omarchy-network: all create_ap runtime state lives in a root-owned directory, never in /tmp.\
[[ $EUID -ne 0 || ( -d /run/create_ap \&\& ! -L /run/create_ap ) ]] || mkdir -m 0755 /run/create_ap || exit 1' \
    "$BUILD_DIR/create_ap" > "$BUILD_DIR/create_ap.patched"
if [[ "$(sha256sum "$BUILD_DIR/create_ap.patched" | cut -d' ' -f1)" != "$PATCHED_SHA" ]]; then
  echo "Error: patched checksum mismatch, refusing to install." >&2
  exit 1
fi
sudo install -D -m 0755 -o root -g root "$BUILD_DIR/create_ap.patched" "$DEST"
echo "==> Installed $DEST (no GUI, no Polkit rule, no shared state in /tmp)."
