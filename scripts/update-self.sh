#!/bin/sh
set -eu

version=$1
export LUXID_INSTALL_DIR=$2
export LUXID_BIN_DIR=$3
export LUXID_RELEASE_URL="https://github.com/jhayonline/luxid/releases/download/v$version"
stage=$(mktemp -d "${TMPDIR:-/tmp}/luxid-update.XXXXXX")
trap 'rm -r -- "$stage"' EXIT
trap 'exit 1' HUP INT TERM
curl -fsSL --max-time 60 -o "$stage/install.sh" "$LUXID_RELEASE_URL/install.sh"
sh "$stage/install.sh" "$version"
