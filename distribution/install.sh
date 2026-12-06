#!/bin/sh
set -eu

fail() { printf '%s\n' "$*" >&2; exit 1; }

if [ "$#" -ne 1 ]; then
    fail "Usage: sh install.sh <version>, for example 0.1.0-preview.2"
fi
version=${1#v}
case "$version" in
    ''|*[!0-9A-Za-z.-]*|.*) fail "Invalid Luxid version: $version" ;;
esac
case "$(uname -s)" in Darwin|Linux) ;; *) fail "Luxid supports macOS and Linux."; esac
for tool in luajit curl tar; do
    command -v "$tool" >/dev/null 2>&1 || fail "Install $tool with your system package manager, then run this installer again."
done

base=${LUXID_INSTALL_DIR:-"${XDG_DATA_HOME:-$HOME/.local/share}/luxid"}
bindir=${LUXID_BIN_DIR:-"$HOME/.local/bin"}
mkdir -p "$base/releases" "$bindir"
base=$(CDPATH= cd "$base" && pwd -P)
bindir=$(CDPATH= cd "$bindir" && pwd -P)
command_path="$bindir/luxid"
if [ -L "$command_path" ]; then
    case "$(readlink "$command_path")" in
        "$base"/releases/*/bin/luxid) ;;
        *) fail "$command_path points to another Luxid installation. Choose another LUXID_BIN_DIR or move the existing link first." ;;
    esac
elif [ -e "$command_path" ]; then
    fail "$command_path already exists. Choose another LUXID_BIN_DIR or move the existing file first."
fi

stage=$(mktemp -d "$base/.install.XXXXXX")
link_stage=
cleanup() {
    rm -r -- "$stage"
    if [ -n "$link_stage" ]; then rm -r -- "$link_stage"; fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

release="luxid-v$version"
asset="$release.tar.gz"
source=${LUXID_RELEASE_URL:-"https://github.com/jhayonline/luxid/releases/download/v$version"}
for file in "$asset" "$asset.sha256"; do
    curl --fail --silent --show-error --location --output "$stage/$file" "$source/$file"
done
expected=$(awk 'NR == 1 { print $1 }' "$stage/$asset.sha256")
if command -v sha256sum >/dev/null 2>&1; then
    actual=$(sha256sum "$stage/$asset")
else
    actual=$(shasum -a 256 "$stage/$asset")
fi
[ "${actual%% *}" = "$expected" ] || fail "The Luxid archive checksum did not match."
tar -xzf "$stage/$asset" -C "$stage"
candidate="$stage/$release"
[ "$(cd "$candidate" && ./bin/luxid --version)" = "Luxid $version" ] || fail "The archive contains an unexpected Luxid version."

lock="$base/.install-lock"
mkdir "$lock" 2>/dev/null || fail "Another Luxid installation is in progress. Retry after it finishes."
trap 'rmdir "$lock"; cleanup' EXIT
target="$base/releases/$version"
if [ -e "$target" ] || [ -L "$target" ]; then
    [ ! -L "$target" ] && diff -qr "$target" "$candidate" >/dev/null || fail "An installation for $version already exists with different files."
else
    mv "$candidate" "$target"
fi
link_stage=$(mktemp -d "$bindir/.luxid-link.XXXXXX")
ln -s "$target/bin/luxid" "$link_stage/luxid"
mv -f "$link_stage/luxid" "$command_path"
printf 'Installed Luxid %s at %s\n' "$version" "$command_path"
case ":$PATH:" in *":$bindir:"*) ;; *) printf 'Add %s to PATH to run luxid.\n' "$bindir" ;; esac
if ! command -v openresty >/dev/null 2>&1; then
    printf '%s\n' 'Install OpenResty with your system package manager to run luxid dev.'
fi
