#!/bin/sh
set -eu

root=$(CDPATH= cd "$(dirname "$0")/.." && pwd -P)
if [ "$#" -ne 2 ]; then
    echo "Usage: distribution/package.sh <git-ref> <output-directory>" >&2
    exit 2
fi
ref=$(git -C "$root" rev-parse --verify "$1^{commit}")
version=$(git -C "$root" show "$ref:src/luxid/VERSION")
case "$version" in
    ''|*[!0-9A-Za-z.-]*|.*) echo "Invalid Luxid version: $version" >&2; exit 1 ;;
esac
name="luxid-v$version.tar.gz"
mkdir -p "$2"
output=$(CDPATH= cd "$2" && pwd -P)
archive="$output/$name"
git -C "$root" archive --format=tar.gz --prefix="luxid-v$version/" --output="$archive" "$ref" \
    bin scripts config resources src/luxid README.md docs
if command -v sha256sum >/dev/null 2>&1; then
    (cd "$output" && sha256sum "$name") > "$archive.sha256"
else
    (cd "$output" && shasum -a 256 "$name") > "$archive.sha256"
fi
git -C "$root" show "$ref:distribution/install.sh" > "$output/install.sh"
printf '%s\n' "$archive" "$archive.sha256" "$output/install.sh"
