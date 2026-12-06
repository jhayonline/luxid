# Request tests and local verification

Place request tests in `src/tests/` and run `luxid test`. Luxid creates a disposable database, applies the app migrations, and runs each test in its own LuaJIT process.

```lua
local Test = require("engine.testing.test")
local client = Test.client()

local response = client:get("/todos")
assert(response.status == 200)
```

Use request tests to check status codes, JSON data, authorization, and persisted changes. Use `luxid routes` to check mounts and `luxid doctor` to diagnose local setup.
