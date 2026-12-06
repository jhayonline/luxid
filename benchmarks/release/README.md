# Backend verification and HTTP benchmarks

Run from the repository root on macOS or Linux with localhost networking enabled. The Lua runners use LuaJIT, LuaSocket, Lua CJSON, OpenResty built with threads, libsodium, SQLite, and OpenSSL. The live performance benchmarks build the Rust HTTP load generator with Cargo. PostgreSQL runs also need pgmoon, client tools, a reachable server, and a role that can create disposable databases. The commands respect the usual PostgreSQL connection variables.

Put OpenResty's Lua CJSON and LuaRocks modules on LuaJIT's module paths before invoking the Lua scripts directly.

```sh
. scripts/lua_path.sh
./benchmarks/release/run.sh
```

The release runner prints the results directory, keeps stdout and stderr per stage, and exits with a failure if any stage fails. SQLite checks and the Luxid HTTP benchmark can run independently of PostgreSQL. For a shorter smoke run, use `./benchmarks/release/run.sh --seconds 1 --warmup 1 --repeats 1`.

## Fresh-app HTTP and worker checks

```sh
luajit benchmarks/release/verify.lua sqlite
luajit benchmarks/release/verify.lua postgres
```

Each invocation generates an app, auth, and an issues controller in a temporary directory. It mounts the example issues controller and policy against the generated user model, migrates and seeds the database, and starts `luxid dev`. The Lua client signs in, creates and reads an issue, checks 401, 422, and 403 responses, and tests token revocation. A SQL count verifies that one issue persisted.

A second OpenResty instance runs two workers. Persistent connections pin requests to two worker PIDs and check that sign-in attempts from both workers share a quota. The HTTP-worker Lua VM rejects inline password hashing, verifying that password work runs through the OpenResty thread pool. Sixteen overlapping requests exercise isolated path parameters and transactions, with eight commits and eight rollbacks. PostgreSQL also checks transaction IDs across a coroutine yield. Diagnostic routes exist only in the temporary test app. Use `--port` to override port 18084.

The PostgreSQL run sends 48 simultaneous requests to one worker, each holding a database connection for 750 ms. The test requires ten active queries at peak, checks successful and rejected requests against the configured waiting limit, and verifies recovery.

## Luxid HTTP performance

```sh
luajit benchmarks/release/measure.lua > luxid-http.jsonl
```

The default run measures bare OpenResty and Luxid on a public JSON read, then Luxid on authenticated SQLite writes in WAL mode. Each app uses one server worker on port 18085. The Rust client uses persistent HTTP/1.1 connections at levels 1, 8, 32, 128, and 256. Each level gets a three-second warm-up and a ten-second sample, repeated three times with rotating framework order. Every batch drains outstanding requests and uses wall-clock time through completion. Each write batch starts with an empty issues table. Lua validates response payloads before timing and reconciles successful writes with the database afterward.

The JSON Lines report includes machine and runtime information, successful requests per second, successful-request p99 in milliseconds, response status counts, transport-error samples, server-process RSS, and load-generator CPU use in cores. The runner raises its soft file descriptor limit to 4096 when permitted, then reports median throughput and median p99 across valid samples. With `--connections` you can test different concurrency levels. Use `--seconds 60` for sustained samples. Use the same machine and power settings across framework comparisons, and record which load generator produced each baseline.

## SQLite dispatch

```sh
./benchmarks/workloads/issues/issues-write.sh --sqlite-dispatch
```

The local SQLite baseline covers three runs of 4,096 authenticated writes at each level. Median rates were 29,163, 6,921, and 7,277 writes/s for 1, 8, and 32 LuaJIT processes. Median p99 values were 0.07, 11.45, and 30.78 ms. All 36,864 measured requests returned 201 and persisted one row each. These samples time the in-process request client and SQLite. [Raw SQLite baseline](../baselines/sqlite-dispatch.json)

## Lapis comparison

Install Lapis on LuaJIT's Lua 5.1 module path.

```sh
luarocks --lua-version=5.1 install lapis 1.20.0
luajit benchmarks/release/measure.lua --database postgres \
  --frameworks bare luxid lapis > framework-comparison.jsonl
```

The two framework apps serve a dynamic `GET /issues/1` with the same JSON object. Both look up the bearer digest and expiry, validate a title, insert the issue into the same PostgreSQL schema, and return the same three fields for an authenticated `POST /issues`. Each uses one worker, a ten-connection pool with twenty waiting slots, and disabled access logging. PostgreSQL runs with writes default to 1, 8, 16, and 30 connections. Use `--workload public` to compare JSON routing without a database. [Lapis actions reference](https://leafo.net/lapis/reference/actions.html)
