#!/bin/sh
# Add the edupkg APT repository to a Debian 13 (trixie) system.
#
#   curl -fsSL https://edupkg.github.io/setup.sh | sudo sh
#   curl -fsSL https://edupkg.github.io/setup.sh | sudo sh -s -- moodle-5.3
#
# Arguments: the components to enable (default: moodle-5.3).
# It installs the repository's signing key in /usr/share/keyrings and writes
# /etc/apt/sources.list.d/edupkg.sources. Read it before running it.
set -eu

BASE=${EDUPKG_BASE:-https://edupkg.github.io}   # override only for testing
KEYRING=/usr/share/keyrings/edupkg-archive-keyring.gpg
SOURCES=/etc/apt/sources.list.d/edupkg.sources
FINGERPRINT=5F8144F8B039C3E0F7288BD6210BDF330106721C
COMPONENTS=${*:-moodle-5.3}

[ "$(id -u)" -eq 0 ] || { echo "edupkg: run as root (sudo)" >&2; exit 1; }
. /etc/os-release
if [ "${ID:-}" != debian ] || [ "${VERSION_CODENAME:-}" != trixie ]; then
    echo "edupkg: only Debian 13 (trixie) is supported; this is ${PRETTY_NAME:-unknown}" >&2
    exit 1
fi

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
curl -fsSL -o "$tmp" "$BASE/edupkg-archive-keyring.gpg"
# Check the key before trusting it.
if command -v gpg >/dev/null 2>&1; then
    got=$(gpg --show-keys --with-colons "$tmp" 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')
    [ "$got" = "$FINGERPRINT" ] || { echo "edupkg: unexpected key fingerprint: $got" >&2; exit 1; }
fi
install -m 0644 "$tmp" "$KEYRING"

cat > "$SOURCES" <<SRC
Types: deb
URIs: $BASE/debian
Suites: trixie
Components: $COMPONENTS
Signed-By: $KEYRING
SRC

apt-get update
echo "edupkg: repository added ($COMPONENTS). Example: apt install moodle moodle-nginx"
