local json = require("cjson")
local Host = require("benchmarks.release.host")
local Support = require("benchmarks.support")
local mode = arg[1] or "--sqlite"
assert(#arg <= 1 and (mode == "--sqlite" or mode == "--sqlite-dispatch" or mode == "--postgres"),
    "Usage: issues-write.sh [--sqlite|--sqlite-dispatch|--postgres]")
local dispatch = mode == "--sqlite-dispatch"
local sqlite = mode ~= "--postgres"
local port = 18083
local root = Support.root

local function dispatch_sample(directory, workers, requests)
    local before = Host.sql("SELECT count(*) FROM issues")
    local processes, timings = {}, {}
    local earliest, latest = math.huge, -math.huge
    return Support.scope(function()
        for index = 1, workers do
            local count = math.floor(requests / workers) + (index <= requests % workers and 1 or 0)
            processes[index] = Support.start({ "luajit", "benchmarks/workloads/issues/issues-write-worker.lua", count },
                { stdin = true, output = directory .. "/worker-" .. index })
        end
        for _, process in ipairs(processes) do
            assert(process:line(10) == "ready", "SQLite worker failed to initialize")
        end
        for _, process in ipairs(processes) do
            process:send("go\n")
            process:close_input()
        end
        for index, process in ipairs(processes) do
            assert(process:wait(60) == 0, "SQLite worker failed\n" .. Support.read(directory .. "/worker-" .. index))
            local output = Support.read(directory .. "/worker-" .. index)
            local start, finish, remaining = output:match("^ready\n(%S+) (%S+)\n(.*)$")
            earliest = math.min(earliest, assert(tonumber(start)))
            latest = math.max(latest, assert(tonumber(finish)))
            for value in remaining:gmatch("%S+") do timings[#timings + 1] = assert(tonumber(value)) end
        end
        local rows = Host.sql("SELECT count(*) FROM issues") - before
        table.sort(timings)
        local successes = #timings
        local p99 = successes > 0 and ("%.2f ms"):format(1000 * timings[math.ceil(0.99 * successes)]) or "n/a"
        print(("%2d Lua processes | %.1f writes/s | p99 %s | 201s %d | new rows %d | failed requests %d"):format(
            workers, successes / (latest - earliest), p99, successes, rows, requests - successes))
        return successes == rows and rows == requests
    end, function()
        for _, process in ipairs(processes) do process:stop() end
    end)
end

local function http_sample(binary, connections, requests)
    local before = Host.sql("SELECT count(*) FROM issues")
    local result = json.decode(Support.run({ binary, "--url", "http://127.0.0.1:" .. port .. "/issues",
        "--connections", connections, "--requests", requests, "--write" }))
    local rows = Host.sql("SELECT count(*) FROM issues") - before
    local p99 = result.successes > 0 and ("%.2f ms"):format(result.p99_ms) or "n/a"
    print(("%2d connections | %.1f writes/s | p99 %s | 201s %d | new rows %d | errors %d"):format(
        connections, result.requests_per_second, p99, result.successes, rows, result.errors))
    if result.transport_error_samples ~= json.null then
        io.stderr:write(json.encode(result.transport_error_samples), "\n")
    end
    return result.errors == 0 and result.successes == requests and rows == requests
end

local function measure(directory, binary)
    local function sample(connections, n)
        if dispatch then return dispatch_sample(directory, connections, n) end
        return http_sample(binary, connections, n)
    end
    local failed = false
    for _, concurrency in ipairs({ 1, 8, sqlite and 32 or 30 }) do
        Host.sql(sqlite and "DELETE FROM issues" or "TRUNCATE issues RESTART IDENTITY")
        print("Warm-up (256 requests)")
        local warm = sample(concurrency, 256)
        print("Measured (4096 requests)")
        local measured = sample(concurrency, 4096)
        failed = failed or not (warm and measured)
        io.flush()
    end
    assert(not failed, "Write benchmark failed its response or persistence check")
end

Support.temp(function(directory)
    local binary = not dispatch and Support.load_binary()
    Host.database(sqlite and "sqlite" or "postgres", directory, function()
        print(Support.run({ root .. "/bin/luxid", "migrate" }))
        local token = Support.run({ "luajit", "-e", [[
            local user = require("examples.users.model"):create({name = "Benchmark"})
            print(require("luxid.auth.auth").issue(user.id))
        ]] })
        Support.env({ LUXID_WRITE_TOKEN = token }, function()
            if dispatch then
                measure(directory)
            else
                local nginx = Host.nginx(directory, root, port, 1)
                Host.server(nginx, root, directory, port, "/issues", function(_, log)
                    local ok, err = pcall(measure, directory, binary)
                    if not ok then error(err .. "\n" .. Support.read(log):sub(-4000), 0) end
                end)
            end
        end)
    end)
end)
