#!/bin/sh
set -eu
. "$(dirname "$0")/banner.sh"

cli=$1
port=$2
shift 2

children=
stop_status=
cleanup() {
    for child in $children; do kill -TERM "$child" 2>/dev/null || :; done
    for child in $children; do wait "$child" 2>/dev/null || :; done
}
trap cleanup EXIT
trap 'stop_status=0' INT TERM
trap 'stop_status=1' HUP

sh "$(dirname "$0")/serve.sh" "$port" &
server=$!
children=$server

for queue do
    if [ -n "$stop_status" ]; then exit "$stop_status"; fi
    "$cli" jobs work --queue "$queue" &
    children="$children $!"
done

while [ -z "$stop_status" ]; do
    for child in $children; do
        if ! kill -0 "$child" 2>/dev/null; then
            status=0
            wait "$child" || status=$?
            if [ -n "$stop_status" ]; then exit "$stop_status"; fi
            if [ "$child" = "$server" ]; then
                luxid_error 'The Luxid development server stopped.' 'Check the server output above for the cause.'
            else
                luxid_error 'A Luxid development worker stopped.' 'Check the worker output above for the cause.'
            fi
            if [ "$status" -eq 0 ]; then status=1; fi
            exit "$status"
        fi
    done
    sleep 0.25 || :
done
exit "$stop_status"
