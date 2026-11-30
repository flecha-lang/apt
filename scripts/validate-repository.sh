#!/usr/bin/env bash
set -euo pipefail

if (($# != 2)); then
  echo "Usage: $0 REPOSITORY_DIR CODENAME" >&2
  exit 2
fi

repository=$1
codename=$2

gpgv \
  --keyring "$repository/flecha-archive-keyring.gpg" \
  "$repository/dists/$codename/InRelease" >/dev/null

packages="$repository/dists/$codename/main/binary-amd64/Packages"
test -s "$packages"
gzip --test "$packages.gz"
cmp "$packages" <(gzip --decompress --stdout "$packages.gz")

grep -Fx 'Package: flecha' "$packages" >/dev/null
grep -Fx 'Architecture: amd64' "$packages" >/dev/null

while IFS= read -r filename; do
  case "$filename" in
    pool/main/f/flecha/*.deb) ;;
    *) echo "Unexpected package path: $filename" >&2; exit 1 ;;
  esac
  test -f "$repository/$filename"
done < <(sed -n 's/^Filename: //p' "$packages")

echo "APT repository metadata and signatures are valid."
