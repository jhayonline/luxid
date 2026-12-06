# Backend verification and HTTP benchmarks

Run from the repository root as an ordinary user on macOS or Linux with localhost networking enabled. Use the same machine and power settings for all comparison runs. Python 3, Go, LuaJIT, OpenResty built with threads, libsodium, SQLite, and OpenSSL are required. Put OpenResty's Lua CJSON and LuaRocks modules on LuaJIT's module paths. PostgreSQL runs also need pgmoon, LuaSocket, PostgreSQL client tools, a reachable server, and a role with permission to create disposable databases. The commands respect the usual PostgreSQL connection variables.

On a Homebrew installation with user-local rocks, one example is:

```sh
. scripts/lua_path.sh
```

After installing the comparison dependencies listed in section 11, run `./benchmarks/release/run.sh` to execute all stages. It prints the path to a fresh results directory, keeps stdout and stderr per stage, and returns a failing status if any stage fails.

## 7–8. Fresh-app HTTP and worker checks

```sh
python3 benchmarks/release/verify.py sqlite
python3 benchmarks/release/verify.py postgres
```

Each invocation runs `luxid new`, `luxid gen auth`, and `luxid gen controller issues` in a temporary directory. The fixture mounts the example issues controller and policy against the generated user model. It migrates the database, provisions two accounts, and starts `luxid dev`. A real HTTP client signs in, creates and reads an issue, checks 401/422/403 responses, signs out, and attempts a revoked write. A separate SQL count verifies that only one issue persisted.

A second OpenResty instance runs two workers. Keep-alive clients pin requests to two observed worker PIDs and alternate ten sign-ins across them. Each worker must authenticate one valid password before the remaining attempts exercise incorrect passwords. The eleventh must return 429. The HTTP-worker Lua VM rejects inline password calls in this test, so successful password verification attempts must run through the configured worker thread pool. Sixteen overlapping requests exercise isolated path parameters and transactions, with eight committed rows and eight intentional rollbacks. PostgreSQL also checks transaction IDs across a coroutine yield. Diagnostic routes exist only inside the temporary test app. Port 18084 is configurable with `--port`.

## 9. Luxid HTTP performance

```sh
python3 benchmarks/release/measure.py > luxid-http.jsonl
```

The default run measures bare OpenResty and Luxid on the public JSON read, and Luxid on authenticated SQLite writes in WAL mode. Each application uses one server worker on port 18085. The driver starts 1, 8, 32, 128, then 256 persistent HTTP/1.1 connections. Each level gets a three-second warm-up and ten-second sample, repeated three times with rotating framework order. Each batch drains outstanding requests and uses wall-clock time through completion. Each measured write batch starts with an empty issues table. The driver validates response payloads before timing, tracks every completed status and transport error, and reconciles every write batch with the database.

The JSON Lines report includes runtime and machine information, successful requests per second, successful-request p99 in milliseconds, response statuses, transport-error samples, server-process RSS after each batch, and load-generator CPU use in cores. The runner raises its soft file descriptor limit to 4096 when permitted, so the 256-connection case has room for client and server sockets. It reports the median rate and median p99 across valid samples at each level. The bare comparison gives the throughput ratio against 0.90 and both p99 values. The highest observed rate is specific to the tested levels. If the rate is still rising at the last level, extend `--connections`. For sustained samples use `--seconds 60`. Inspect client CPU and memory pressure when interpreting a plateau on a shared host.

## 10. Database behavior

The verification commands above check the 50-issue/five-author case. The PostgreSQL run also sends 48 simultaneous requests to a single worker whose connections are held for 750 ms. An independent database connection samples active queries. The check requires the pool to reach its configured ten active connections, observes successful and rejected requests, confirms the OpenResty backlog-overflow diagnostic, and verifies recovery. Its output reports the actual HTTP status counts. This probe uses a disposable database.

```sh
./benchmarks/workloads/issues/issues-write.sh --sqlite-dispatch
```

The [local SQLite samples](../baselines/sqlite-dispatch.json) cover three runs of 4,096 authenticated writes at each level. The median rates were 29,163, 6,921, and 7,277 writes/s for 1, 8, and 32 Lua processes. Median p99 values were 0.07, 11.45, and 30.78 ms. All 36,864 measured requests returned 201 and persisted one row each. These samples time the in-process request client and SQLite. HTTP throughput requires the live benchmark above.

## 11. Lapis and Fastify comparison

Install Lapis for LuaJIT's Lua 5.1 module path, then install the comparison-only Node dependencies. The Fastify fixture uses Node 20+.

```sh
luarocks --lua-version=5.1 install lapis 1.20.0
npm install --prefix benchmarks/release
python3 benchmarks/release/measure.py --database postgres \
  --frameworks bare luxid lapis fastify > framework-comparison.jsonl
```

The three framework applications each serve a dynamic `GET /issues/1` with the same JSON object. Their authenticated `POST /issues` looks up the bearer digest and expiry, validates a title, inserts the issue into the same PostgreSQL schema, and returns the same three fields. They use one application process, a ten-connection pool with twenty waiting slots, access logging disabled, and the same load client and machine. Lapis uses OpenResty and pgmoon. Fastify uses Node and pg. Each run checks a missing record, unauthorized write, invalid title, and persisted success before measurements. Use `--workload public` to compare JSON routing without a database. The report records the actual framework versions. See the [Lapis actions reference](https://leafo.net/lapis/reference/actions.html) and [Fastify routes reference](https://fastify.dev/docs/latest/Reference/Routes/).

Live HTTP throughput, multi-worker results, native PostgreSQL pool saturation, and comparison rankings are pending a network-enabled run. The development sandbox denied localhost socket operations and access to native PostgreSQL. The query-count check passed on SQLite and embedded PostgreSQL.
