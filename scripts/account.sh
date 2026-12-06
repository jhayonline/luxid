#!/bin/sh
set -eu
. "$(dirname "$0")/lua_path.sh"
. "$(dirname "$0")/banner.sh"
if [ -t 0 ]; then
    settings=$(stty -g)
    trap 'stty "$settings"; echo >&2' EXIT
    trap 'exit 1' INT TERM HUP
    luxid_style '1' 'New password: ' >&2
    stty -echo
fi
luajit "$(dirname "$0")/../src/engine/auth/account.lua" "$@"
