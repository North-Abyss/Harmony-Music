#!/usr/bin/env bash
# Harmony Music — Linux install / update / uninstall helper
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/North-Abyss/Harmony-Music/main/scripts/install.sh | bash -s -- [install|update|uninstall] [auto|deb|rpm|arch] [--version vX.Y.Z]
set -euo pipefail

REPO="North-Abyss/Harmony-Music"
PKG_NAME="harmonymusic"
ARCH_INSTALL_DIR="/opt/harmonymusic"
ARCH_BIN_LINK="/usr/local/bin/harmonymusic"
ARCH_DESKTOP_FILE="/usr/local/share/applications/harmonymusic.desktop"
TMPDIR_CLEANUP=""

trap '[[ -n "${TMPDIR_CLEANUP:-}" ]] && rm -rf "$TMPDIR_CLEANUP"' EXIT

ACTION="install"
TARGET="auto"
VERSION="latest"

usage() {
  cat <<'EOF'
Usage: install.sh [install|update|uninstall] [auto|deb|rpm|arch] [--version vX.Y.Z]

Actions:
  install     Install the latest (or specified) release (default)
  update      Update an existing installation to the latest (or specified) release
  uninstall   Remove Harmony Music from the system

Targets:
  auto        Auto-detect deb / rpm / arch (default)
  deb         Debian / Ubuntu (.deb via apt)
  rpm         Fedora / RHEL / openSUSE (.rpm via dnf / zypper / rpm)
  arch        Arch Linux (.tar.gz extracted to /opt/harmonymusic)

Options:
  --version   Release tag to install (e.g. v1.13.5). Defaults to latest.
  -h, --help  Show this help message.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    install|update|uninstall) ACTION="$1" ;;
    --install) ACTION="install" ;;
    --update) ACTION="update" ;;
    --uninstall|--remove|--delete) ACTION="uninstall" ;;
    auto|deb|rpm|arch) TARGET="$1" ;;
    --deb) TARGET="deb" ;;
    --rpm) TARGET="rpm" ;;
    --arch) TARGET="arch" ;;
    --version|-v)
      shift
      VERSION="${1:?Missing value for --version}"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage
      exit 1
      ;;
  esac
  shift
done

detect_target() {
  if [[ "$TARGET" != "auto" ]]; then
    echo "$TARGET"
    return
  fi
  if command -v apt-get >/dev/null 2>&1 && command -v dpkg >/dev/null 2>&1; then
    echo "deb"
  elif command -v dnf >/dev/null 2>&1 || command -v zypper >/dev/null 2>&1 || command -v rpm >/dev/null 2>&1; then
    echo "rpm"
  elif command -v pacman >/dev/null 2>&1; then
    echo "arch"
  else
    echo "Could not auto-detect package manager. Pass one of: deb, rpm, arch." >&2
    exit 1
  fi
}

fetch_tag() {
  if [[ "$VERSION" != "latest" ]]; then
    if [[ "$VERSION" == v* ]]; then
      echo "$VERSION"
    else
      echo "v$VERSION"
    fi
    return
  fi
  local tag
  tag="$(curl -fsSL "https://api.github.com/repos/${REPO}/releases/latest" \
    | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n1)"
  if [[ -z "$tag" ]]; then
    echo "Failed to resolve latest release tag from GitHub." >&2
    exit 1
  fi
  echo "$tag"
}

verify_checksum() {
  local dir="$1" file="$2" tag="$3"
  local sum_file="${dir}/harmonymusic-${tag}.sha256sum"
  local sum_url="https://github.com/${REPO}/releases/download/${tag}/harmonymusic-${tag}.sha256sum"
  if command -v sha256sum >/dev/null 2>&1 && curl -fsSL "$sum_url" -o "$sum_file" 2>/dev/null; then
    if grep -q " ${file}$" "$sum_file"; then
      echo "Verifying SHA256 checksum..."
      (cd "$dir" && grep " ${file}$" "$sum_file" | sha256sum -c -)
    fi
  fi
}

do_uninstall() {
  local target="$1"
  echo "Uninstalling Harmony Music (${target})..."
  case "$target" in
    deb)
      sudo apt-get remove -y "$PKG_NAME"
      ;;
    rpm)
      if command -v dnf >/dev/null 2>&1; then
        sudo dnf remove -y "$PKG_NAME"
      elif command -v zypper >/dev/null 2>&1; then
        sudo zypper remove -y "$PKG_NAME"
      else
        sudo rpm -e "$PKG_NAME"
      fi
      ;;
    arch)
      sudo rm -rf "$ARCH_INSTALL_DIR" "$ARCH_BIN_LINK" "$ARCH_DESKTOP_FILE"
      echo "Removed ${ARCH_INSTALL_DIR}, ${ARCH_BIN_LINK}, and ${ARCH_DESKTOP_FILE}."
      ;;
  esac
  echo "Done."
}

do_install_or_update() {
  local target="$1"
  local tag ver asset tmpdir url
  tag="$(fetch_tag)"
  ver="${tag#v}"

  case "$target" in
    deb)  asset="harmonymusic-${ver}-linux.deb" ;;
    rpm)  asset="harmonymusic-${ver}-linux.rpm" ;;
    arch) asset="harmonymusic-${ver}-linux.tar.gz" ;;
  esac

  url="https://github.com/${REPO}/releases/download/${tag}/${asset}"
  tmpdir="$(mktemp -d)"
  TMPDIR_CLEANUP="$tmpdir"
  chmod 0755 "$tmpdir"

  echo "Downloading ${asset} (${tag})..."
  curl -fL --progress-bar "$url" -o "${tmpdir}/${asset}"
  chmod 0644 "${tmpdir}/${asset}"
  verify_checksum "$tmpdir" "$asset" "$tag"

  case "$target" in
    deb)
      sudo apt-get install -y "${tmpdir}/${asset}"
      ;;
    rpm)
      if command -v dnf >/dev/null 2>&1; then
        sudo dnf install -y "${tmpdir}/${asset}"
      elif command -v zypper >/dev/null 2>&1; then
        sudo zypper install -y --allow-unsigned-rpm "${tmpdir}/${asset}"
      else
        sudo rpm -Uvh "${tmpdir}/${asset}"
      fi
      ;;
    arch)
      sudo rm -rf "$ARCH_INSTALL_DIR"
      sudo mkdir -p "$ARCH_INSTALL_DIR"
      sudo tar -xzf "${tmpdir}/${asset}" -C "$ARCH_INSTALL_DIR"
      local bin_path
      bin_path="$(find "$ARCH_INSTALL_DIR" -maxdepth 3 -type f -name "$PKG_NAME" | head -n1)"
      if [[ -z "$bin_path" ]]; then
        echo "Could not locate '${PKG_NAME}' binary inside archive." >&2
        exit 1
      fi
      sudo chmod +x "$bin_path"
      sudo ln -sf "$bin_path" "$ARCH_BIN_LINK"
      sudo tee "$ARCH_DESKTOP_FILE" >/dev/null <<EOF
[Desktop Entry]
Name=Harmony Music
Comment=A cross platform app for music streaming
Exec=${ARCH_BIN_LINK}
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Music;
EOF
      echo "Installed to ${ARCH_INSTALL_DIR} (linked to ${ARCH_BIN_LINK})."
      echo "Note: ensure runtime libs are installed (e.g. sudo pacman -S --needed mpv libayatana-appindicator)."
      ;;
  esac

  echo "Harmony Music ${tag} ${ACTION} completed."
}

RESOLVED_TARGET="$(detect_target)"
if [[ "$ACTION" == "uninstall" ]]; then
  do_uninstall "$RESOLVED_TARGET"
else
  do_install_or_update "$RESOLVED_TARGET"
fi
