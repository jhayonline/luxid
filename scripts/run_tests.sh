#!/bin/sh
set -eu
. "$(dirname "$0")/lua_path.sh"

luxid=$1
if [ -f src/application.lua ]; then
    set -- src/tests/*.lua
else
    set -- features/*/test.lua
fi
if [ ! -f "$1" ]; then
    echo "No application tests found"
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
failed=0
for file do
    if luajit -e 'require("engine.core.project")' "$file"; then
        echo "PASS $file"
    else
        echo "FAIL $file" >&2
        failed=$((failed + 1))
    fi
done
echo "$(($# - failed)) passed, $failed failed"
[ "$failed" -eq 0 ]
