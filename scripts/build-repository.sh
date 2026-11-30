#!/usr/bin/env bash
set -euo pipefail

if (($# != 4)); then
  echo "Usage: $0 PACKAGE_DIR OUTPUT_DIR CODENAME GPG_KEY_ID" >&2
  exit 2
fi

package_dir=$1
output=$2
codename=$3
key_id=$4

case "$codename" in
  *[!A-Za-z0-9._-]*|'') echo "Invalid APT codename: $codename" >&2; exit 2 ;;
esac

for command_name in apt-ftparchive dpkg-deb dpkg-scanpackages gpg gzip; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "$command_name is required to build the APT repository." >&2
    exit 1
  }
done

test -d "$package_dir"
test -n "$output"
test -n "$key_id"
mkdir -p "$output"
output=$(realpath "$output")
[[ "$output" != / ]] || {
  echo "Refusing to build an APT repository at /" >&2
  exit 2
}

shopt -s nullglob
packages=("$package_dir"/*.deb)
((${#packages[@]} > 0)) || {
  echo "No Debian packages found in $package_dir" >&2
  exit 1
}

pool="$output/pool/main/f/flecha"
binary="$output/dists/$codename/main/binary-amd64"
rm -rf -- "$output/dists/$codename" "$pool"
mkdir -p "$pool" "$binary"

declare -A versions=()
for package in "${packages[@]}"; do
  package_name=$(dpkg-deb --field "$package" Package)
  architecture=$(dpkg-deb --field "$package" Architecture)
  version=$(dpkg-deb --field "$package" Version)

  [[ "$package_name" == flecha ]] || {
    echo "$package: expected Package: flecha, found $package_name" >&2
    exit 1
  }
  [[ "$architecture" == amd64 ]] || {
    echo "$package: expected Architecture: amd64, found $architecture" >&2
    exit 1
  }
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
    echo "$package: invalid Flecha version: $version" >&2
    exit 1
  }
  [[ -z "${versions[$version]:-}" ]] || {
    echo "Duplicate Flecha version: $version" >&2
    exit 1
  }
  versions[$version]=1
  install -m 0644 "$package" "$pool/"
done

(
  cd "$output"
  # The qualified release asset uses an x86_64 filename while its Debian
  # control metadata correctly declares amd64. Architecture was validated
  # above; --arch would incorrectly filter by the filename suffix.
  dpkg-scanpackages --multiversion pool \
    > "dists/$codename/main/binary-amd64/Packages"
)
gzip -n -9 -c "$binary/Packages" > "$binary/Packages.gz"

release="$output/dists/$codename/Release"
apt-ftparchive \
  -o "APT::FTPArchive::Release::Origin=Flecha" \
  -o "APT::FTPArchive::Release::Label=Flecha" \
  -o "APT::FTPArchive::Release::Suite=$codename" \
  -o "APT::FTPArchive::Release::Codename=$codename" \
  -o "APT::FTPArchive::Release::Architectures=amd64" \
  -o "APT::FTPArchive::Release::Components=main" \
  -o "APT::FTPArchive::Release::Description=Official Flecha packages" \
  release "$output/dists/$codename" > "$release"

sign() {
  printf '%s\n' "${GPG_PASSPHRASE:-}" | gpg \
    --batch \
    --yes \
    --pinentry-mode loopback \
    --passphrase-fd 0 \
    --local-user "$key_id" \
    "$@"
}

sign --clearsign --output "$output/dists/$codename/InRelease" "$release"
sign --armor --detach-sign \
  --output "$output/dists/$codename/Release.gpg" "$release"

gpg --batch --export "$key_id" > "$output/flecha-archive-keyring.gpg"
gpg --batch --armor --export "$key_id" > "$output/flecha-archive-keyring.asc"
