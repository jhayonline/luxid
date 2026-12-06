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
