#!/bin/sh
set -eu
. "$(dirname "$0")/lua_path.sh"
. "$(dirname "$0")/banner.sh"

source_dir=$(cd "$(dirname "$0")/.." && pwd -P)
case "$1" in
    /*) target=$1 ;;
    *) target=./$1 ;;
esac
cd "$target"
case "$(pwd -P)/" in
    "$source_dir/") luxid_heading 'Already using the supplied checkout'; exit 0 ;;
    "$source_dir/src/engine/"*) echo "Expected an app outside the source engine directory" >&2; exit 1 ;;
esac
if [ ! -f src/application.lua ] && { [ ! -f application.lua ] || [ ! -d features ]; }; then
    echo "Expected a generated app directory" >&2
    exit 1
fi
exec luajit "$source_dir/src/engine/cli/upgrade.lua" "$source_dir"
