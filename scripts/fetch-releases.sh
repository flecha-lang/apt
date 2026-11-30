#!/usr/bin/env bash
set -euo pipefail

if (($# != 2)); then
  echo "Usage: $0 RELEASES.json OUTPUT_DIR" >&2
  exit 2
fi

manifest=$1
output=$2

for command_name in gh jq sha256sum; do
  command -v "$command_name" >/dev/null 2>&1 || {
    echo "$command_name is required to fetch Flecha releases." >&2
    exit 1
  }
done

jq -e '
  .schema == 1 and
  (.repository | test("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$")) and
  (.releases | type == "array" and length > 0) and
  all(.releases[];
    (.version | test("^[0-9]+\\.[0-9]+\\.[0-9]+$")) and
    (.asset | test("^flecha-[0-9]+\\.[0-9]+\\.[0-9]+-linux-x86_64\\.deb$")) and
    (.sha256 | test("^[0-9a-f]{64}$")))
' "$manifest" >/dev/null

mkdir -p "$output"
repository=$(jq -r '.repository' "$manifest")

while IFS=$'\t' read -r version asset expected_sha256; do
  case "$asset" in
    */*|.*) echo "Invalid release asset name: $asset" >&2; exit 2 ;;
  esac
  expected_asset="flecha-$version-linux-x86_64.deb"
  [[ "$asset" == "$expected_asset" ]] || {
    echo "Release $version must use asset $expected_asset, found $asset" >&2
    exit 2
  }

  package="$output/$asset"
  gh release download "v$version" \
    --repo "$repository" \
    --pattern "$asset" \
    --dir "$output" \
    --clobber

  printf '%s  %s\n' "$expected_sha256" "$package" | sha256sum --check --status || {
    echo "Checksum verification failed for $asset" >&2
    exit 1
  }
  gh attestation verify "$package" --repo "$repository" >/dev/null
  echo "Verified $asset ($expected_sha256)"
done < <(jq -r '.releases[] | [.version, .asset, .sha256] | @tsv' "$manifest")
