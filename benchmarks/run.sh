#!/bin/sh
set -eu

for tool in openresty wrk curl python3; do
    command -v "$tool" >/dev/null || { echo "Missing benchmark dependency: $tool" >&2; exit 1; }
done

root=$(CDPATH= cd "$(dirname "$0")/.." && pwd)
prefix=$(mktemp -d)
started=false
cleanup() {
    if [ "$started" = true ]; then
        openresty -p "$prefix/" -c "$root/benchmarks/nginx.conf" -s stop
    fi
    rm -rf "$prefix"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
mkdir "$prefix/logs"
ln -s "$root" "$prefix/source"
openresty -p "$prefix/" -c "$root/benchmarks/nginx.conf"
started=true

base=http://127.0.0.1:18080
for path in bare issues/1; do
    curl -fsS "$base/$path" | tee "$prefix/response"
    # cjson does not guarantee object key order.
    python3 -c 'import json, sys; assert json.load(open(sys.argv[1])) == {"id": 1, "title": "First issue"}' "$prefix/response"
    echo
    echo "GET /$path (5s warm-up, 30s sample)"
    wrk -t2 -c32 -d5s "$base/$path" >/dev/null
    wrk -t2 -c32 -d30s --latency "$base/$path"
    worker=$(pgrep -P "$(cat "$prefix/logs/nginx.pid")")
    echo "Worker RSS after sample (KiB)"
    ps -o rss= -p "$worker"
done
