#!/bin/sh
set -eu
. "$(dirname "$0")/lua_path.sh"
. "$(dirname "$0")/banner.sh"

source_dir=$(cd "$(dirname "$0")/.." && pwd -P)
case "$1" in
    /*) target=$1 ;;
    *) target=./$1 ;;
esac
if ! cd "$target" 2>/dev/null; then
    luxid_error "Luxid could not open the project directory $1." 'Pass the path to an existing Luxid project.'
    exit 1
fi
case "$(pwd -P)/" in
    "$source_dir/") luxid_heading 'Already using the supplied checkout'; exit 0 ;;
    "$source_dir/src/engine/"*) luxid_error 'Expected an app outside the source engine directory.'; exit 1 ;;
esac
if [ ! -f src/application.lua ] && { [ ! -f application.lua ] || [ ! -d features ]; }; then
    luxid_error 'Expected a generated app directory.' 'Pass the project root that contains src/application.lua.'
    exit 1
fi
exec luajit "$source_dir/src/engine/cli/upgrade.lua" "$source_dir"
