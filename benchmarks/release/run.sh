#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
. scripts/lua_path.sh
exec luajit benchmarks/release/run.lua "$@"
