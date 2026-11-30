#!/usr/bin/env bash
set -euo pipefail

readonly REPOSITORY_URL='https://apt.flecha-lang.org'
readonly ARCHIVE_KEY_SHA256='13c0f676dc35f28dbb5510fb6206ce18fa17ff398982d102bac700b290c5316b'
readonly SOURCES_SHA256='2beca0d7efe69ce5080eac66cd260307eb920fe7f92494ed45bee5cbcd9edd26'
readonly KEYRING_PATH='/etc/apt/keyrings/flecha-archive-keyring.gpg'
readonly SOURCES_PATH='/etc/apt/sources.list.d/flecha.sources'

fail() {
  echo "Flecha installer: $*" >&2
  exit 1
}

if (($# != 0)); then
  fail 'this installer does not accept arguments.'
fi

if ((EUID != 0)); then
  fail 'run as root, for example: curl -fsSL https://apt.flecha-lang.org/install.sh | sudo bash'
fi

PATH='/usr/sbin:/usr/bin:/sbin:/bin'
export PATH
umask 022

for command_name in apt-get curl dpkg install mktemp mv rm sha256sum; do
  command -v "$command_name" >/dev/null 2>&1 || \
    fail "$command_name is required."
done

[[ "$(dpkg --print-architecture)" == amd64 ]] || \
  fail 'only amd64 Debian and Ubuntu systems are currently supported.'

[[ -r /etc/os-release ]] || fail '/etc/os-release is required.'
# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-}" in
  debian|ubuntu) ;;
  *) fail 'only Debian and Ubuntu are currently supported.' ;;
esac

work_dir=$(mktemp -d '/tmp/flecha-install.XXXXXXXXXX')
keyring_tmp=''
sources_tmp=''
cleanup() {
  rm -rf -- "$work_dir"
  [[ -z "$keyring_tmp" ]] || rm -f -- "$keyring_tmp"
  [[ -z "$sources_tmp" ]] || rm -f -- "$sources_tmp"
}
trap cleanup EXIT

download() {
  local name=$1
  curl \
    --proto '=https' \
    --proto-redir '=https' \
    --tlsv1.2 \
    --fail \
    --show-error \
    --silent \
    --location \
    --retry 3 \
    --connect-timeout 15 \
    --max-time 120 \
    --output "$work_dir/$name" \
    "$REPOSITORY_URL/$name"
}

echo 'Downloading the Flecha repository configuration...'
download 'flecha-archive-keyring.gpg'
download 'flecha.sources'

printf '%s  %s\n' \
  "$ARCHIVE_KEY_SHA256" "$work_dir/flecha-archive-keyring.gpg" \
  | sha256sum --check --status - \
  || fail 'the downloaded archive keyring did not match the expected checksum.'
printf '%s  %s\n' \
  "$SOURCES_SHA256" "$work_dir/flecha.sources" \
  | sha256sum --check --status - \
  || fail 'the downloaded source definition did not match the expected checksum.'

install -d -m 0755 /etc/apt/keyrings /etc/apt/sources.list.d
keyring_tmp=$(mktemp '/etc/apt/keyrings/flecha-archive-keyring.gpg.XXXXXXXXXX')
sources_tmp=$(mktemp '/etc/apt/sources.list.d/flecha.sources.XXXXXXXXXX')
install -o root -g root -m 0644 \
  "$work_dir/flecha-archive-keyring.gpg" "$keyring_tmp"
install -o root -g root -m 0644 "$work_dir/flecha.sources" "$sources_tmp"
mv -f -- "$keyring_tmp" "$KEYRING_PATH"
keyring_tmp=''
mv -f -- "$sources_tmp" "$SOURCES_PATH"
sources_tmp=''

echo 'Updating APT and installing Flecha...'
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y flecha

echo 'Flecha was installed successfully.'
flecha --version
