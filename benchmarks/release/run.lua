local Support = require("benchmarks.support")
local directory = Support.run({ "mktemp", "-d", (os.getenv("TMPDIR") or "/tmp") .. "/luxid-release.XXXXXX" })
local failed = false
print("Release verification output: " .. directory)
io.flush()

local function stage(name, command, append_options)
    if append_options then
        for _, value in ipairs(arg) do command[#command + 1] = value end
    end
    local log = directory .. "/" .. name
    local process = Support.start(command, { output = log, stderr = log .. ".stderr" })
    local status = Support.scope(function() return process:wait() end, function() process:stop() end)
    if status == 0 then
        print("PASS " .. name)
        io.flush()
    else
        io.stderr:write("FAIL " .. name .. " (see " .. log .. ".stderr)\n")
        failed = true
    end
end

local function available(command)
    local process = Support.start(command, { output = "/dev/null" })
    return Support.scope(function() return process:wait(5) == 0 end, function() process:stop() end)
end

stage("sqlite-dispatch.log", { "luajit", "benchmarks/workloads/issues/issues-write.lua", "--sqlite-dispatch" })
local port, err = Support.free_port()
if not port then
    print("SKIP live HTTP stages: " .. tostring(err))
else
    stage("sqlite-http.log", { "luajit", "benchmarks/release/verify.lua", "sqlite", "--port", port })
    stage("luxid-http.jsonl", { "luajit", "benchmarks/release/measure.lua", "--port", assert(Support.free_port()) }, true)

    local pg_host, pg_port = os.getenv("PGHOST") or "127.0.0.1", os.getenv("PGPORT") or "5432"
    if available({ "pg_isready", "-h", pg_host, "-p", pg_port, "-t", 2 }) then
        stage("postgres-http.log", {
            "luajit", "benchmarks/release/verify.lua", "postgres", "--port", assert(Support.free_port()),
        })
        if available({ "luarocks", "--lua-version=5.1", "show", "lapis", "--mversion" }) then
            stage("comparison.jsonl", {
                "luajit", "benchmarks/release/measure.lua", "--port", assert(Support.free_port()),
                "--database", "postgres", "--frameworks", "bare", "luxid", "lapis",
            }, true)
        else
            print("SKIP comparison: install LuaRocks Lapis")
        end
    else
        print(("SKIP PostgreSQL HTTP and comparison stages: PostgreSQL is not reachable at %s:%s"):format(pg_host, pg_port))
    end
end
os.exit(failed and 1 or 0)
