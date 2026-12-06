#!/bin/sh
set -eu
. "$(dirname "$0")/lua_path.sh"
. "$(dirname "$0")/banner.sh"

luxid=$1
if [ -f src/application.lua ]; then
    set -- src/tests/*.lua
else
    set -- features/*/test.lua
fi
if [ ! -f "$1" ]; then
    luxid_heading 'No application tests found'
    exit 0
fi

driver=$(luajit -e 'require("engine.core.project").load(); print(require("engine.database.database").driver)')
if [ "$driver" = sqlite ]; then
    runtime=$(mktemp -d)
    trap 'rm -rf "$runtime"' EXIT
    trap 'exit 1' HUP INT TERM
    export LUXID_SQLITE_PATH="$runtime/test.db"
elif [ "$driver" = mysql ]; then
    export MYSQLDATABASE="luxid_test_$(date +%s)_$$"
    created=false
    cleanup() {
        if [ "$created" = true ]; then
            luajit -e 'require("engine.database.drivers.mysql").drop_database(os.getenv("MYSQLDATABASE"))' || exit 1
        fi
    }
    trap cleanup EXIT
    interrupted=false
    trap 'interrupted=true' HUP INT TERM
    luajit -e 'require("engine.database.drivers.mysql").create_database(os.getenv("MYSQLDATABASE"))'
    created=true
    trap 'exit 1' HUP INT TERM
    [ "$interrupted" = false ] || exit 1
else
    export PGHOST=${PGHOST:-127.0.0.1}
    export PGUSER=${PGUSER:-${USER:-postgres}}
    export PGDATABASE="luxid_test_$(date +%s)_$$"
    created=false
    cleanup() {
        if [ "$created" = true ]; then
            dropdb --maintenance-db=postgres "$PGDATABASE" || exit 1
        fi
    }
    trap cleanup EXIT
    interrupted=false
    trap 'interrupted=true' HUP INT TERM
    createdb --maintenance-db=postgres "$PGDATABASE"
    created=true
    trap 'exit 1' HUP INT TERM
    [ "$interrupted" = false ] || exit 1
fi

"$luxid" migrate
if luxid_terminal; then
    printf '\n'
    luxid_heading 'Application tests'
fi
failed=0
for file do
    if luajit -e 'require("engine.core.project")' "$file"; then
        luxid_style '1;32' PASS
        printf ' %s\n' "$file"
    else
        {
            luxid_style '1;31' FAIL
            printf ' %s\n' "$file"
        } >&2
        failed=$((failed + 1))
    fi
done
if luxid_terminal; then printf '\n'; fi
luxid_style '1;32' "$(($# - failed)) passed"
printf ', '
if [ "$failed" -eq 0 ]; then
    printf '0 failed'
else
    luxid_style '1;31' "$failed failed"
fi
printf '\n'
[ "$failed" -eq 0 ]
