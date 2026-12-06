#!/bin/sh
set -eu

root=$(CDPATH= cd "$(dirname "$0")/../.." && pwd)
cd "$root"
. scripts/lua_path.sh
results=$(mktemp -d "${TMPDIR:-/tmp}/luxid-release.XXXXXX")
printf 'Release verification output: %s\n' "$results"
export PYTHONDONTWRITEBYTECODE=1
failed=0
live_network=true
free_port() {
    python3 - <<'PY'
import socket
with socket.socket() as sock:
    sock.bind(("127.0.0.1", 0))
    print(sock.getsockname()[1])
PY
}
if ! python3 - <<'PY'
import socket
try:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
except OSError:
    raise SystemExit(1)
PY
then
    live_network=false
    echo "SKIP live HTTP stages: this environment does not permit localhost binds"
fi

stage() {
    name=$1
    shift
    if "$@" > "$results/$name" 2> "$results/$name.stderr"; then
        echo "PASS $name"
    else
        echo "FAIL $name (see $results/$name.stderr)" >&2
        failed=1
    fi
}

stage sqlite-dispatch.log ./benchmarks/workloads/issues/issues-write.sh --sqlite-dispatch
if [ "$live_network" = true ]; then
    stage sqlite-http.log python3 benchmarks/release/verify.py sqlite --port "$(free_port)"
    if pg_isready -h "${PGHOST:-127.0.0.1}" -p "${PGPORT:-5432}" -t 2 >/dev/null 2>&1; then
        stage postgres-http.log python3 benchmarks/release/verify.py postgres --port "$(free_port)"
        stage luxid-http.jsonl python3 benchmarks/release/measure.py --port "$(free_port)"
        if node -e 'require("fastify"); require("pg")' >/dev/null 2>&1 && luarocks --lua-version=5.1 show lapis --mversion >/dev/null 2>&1; then
            stage comparison.jsonl python3 benchmarks/release/measure.py --database postgres --frameworks bare luxid lapis fastify
        else
            echo "SKIP comparison: install benchmarks/release npm dependencies and LuaRocks Lapis"
        fi
    else
        echo "SKIP PostgreSQL HTTP and comparison stages: PostgreSQL is not reachable at ${PGHOST:-127.0.0.1}:${PGPORT:-5432}"
    fi
else
    echo "SKIP sqlite-http.log, postgres-http.log, luxid-http.jsonl, comparison.jsonl"
fi
if [ -f benchmarks/release/package-lock.json ]; then cp benchmarks/release/package-lock.json "$results/"; fi
exit "$failed"
