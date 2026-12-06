#!/bin/sh
set -eu
root=$(cd "$(dirname "$0")/.." && pwd -P)
. "$root/scripts/lua_path.sh"
. "$root/scripts/banner.sh"

port=$1
export PGUSER=${PGUSER:-${USER:-$(id -un)}}
command -v openresty >/dev/null || {
    luxid_error 'Luxid could not find OpenResty on PATH.' 'Install OpenResty, add its bin directory to PATH, and run luxid doctor.'
    exit 1
}
test -f src/application.lua || test -f application.lua || {
    luxid_error 'Luxid could not find an application entry point.' 'Run luxid dev from the directory containing src/application.lua.'
    exit 1
}

runtime=$(mktemp -d)
server=
cleanup() {
    if [ -n "$server" ]; then
        kill -TERM "$server" 2>/dev/null || :
        wait "$server" 2>/dev/null || :
    fi
    rm -rf "$runtime"
}
trap cleanup EXIT
trap 'exit 0' INT TERM
trap 'exit 1' HUP

mkdir "$runtime/logs"
ln -s "$PWD" "$runtime/source"
luajit -e 'require("engine.core.env").write_nginx_directives(".env")' > "$runtime/env.conf"
luajit -e 'local env = require("engine.core.env"); env.load(".env"); env.write_nginx_http_directives()' > "$runtime/env-http.conf"
awk -v port="$port" -v env_file="$runtime/env.conf" -v http_env_file="$runtime/env-http.conf" '
    $0 == "@DOTENV_DIRECTIVES@" {
        while ((getline directive < env_file) > 0) print directive
        close(env_file)
        next
    }
    $0 == "    @DOTENV_HTTP_DIRECTIVES@" {
        while ((getline directive < http_env_file) > 0) print "    " directive
        close(http_env_file)
        next
    }
    { gsub("@PORT@", port); print }
' "$root/config/openresty/serve.conf" > "$runtime/nginx.conf"
luxid_banner "$root" >&2
start_server() {
    openresty -e stderr -p "$runtime/" -c nginx.conf &
    server=$!
}

fingerprint() {
    find -L . \
        -path './.git' -prune -o \
        -path './.luxid' -prune -o \
        -path './storage' -prune -o \
        -type f \( -name '*.lua' -o -name '*.conf' \) -print0 \
        | xargs -0 cksum | cksum | awk '{ print $1 ":" $2 }'
}
previous=$(fingerprint)
reloading=false
{
    url="http://127.0.0.1:$port"
    if luxid_terminal; then
        luxid_heading 'Development server'
        luxid_row 8 'Local' "$url"
        luxid_row 8 'Reload' 'Watching Lua and OpenResty config files'
        luxid_row 8 'Stop' 'Press Ctrl-C'
        printf '\n'
    else
        printf 'Starting Luxid at %s\n' "$url"
        printf 'Watching Lua and OpenResty config files for changes\n'
    fi
} >&2
start_server
while sleep 0.5; do
    if [ -n "$server" ] && ! kill -0 "$server" 2>/dev/null; then
        status=0
        wait "$server" || status=$?
        server=
        if [ "$reloading" = false ]; then
            if [ "$status" -eq 0 ]; then status=1; fi
            exit "$status"
        fi
        luxid_error 'Luxid could not restart the server.' 'Check the server output above. Saving a fix will trigger another reload.'
    fi
    current=$(fingerprint)
    if [ "$current" != "$previous" ]; then
        echo "Detected a code change; restarting Luxid" >&2
        if [ -n "$server" ]; then
            kill -TERM "$server" 2>/dev/null || :
            wait "$server" 2>/dev/null || :
        fi
        previous=$current
        reloading=true
        start_server
    fi
done
