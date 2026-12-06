local json = require("cjson")
local Host = require("benchmarks.release.host")
local Support = require("benchmarks.support")
local root = Support.root

local choices = {
    frameworks = { bare = true, luxid = true, lapis = true },
    database = { sqlite = true, postgres = true },
    workload = { public = true, writes = true, both = true },
}
local settings = {
    frameworks = { "bare", "luxid" }, workload = "both", database = "sqlite",
    connections = { 1, 8, 32, 128, 256 }, seconds = 10, warmup = 3, repeats = 3, port = 18085,
}

local function positive(value)
    local number = tonumber(value)
    assert(number and number > 0 and number < math.huge and number % 1 == 0, "expected a positive integer")
    return number
end

local specified = {}
local index = 1
while index <= #arg do
    local key = arg[index]:match("^%-%-([a-z]+)$")
    assert(key and settings[key] ~= nil,
        "Usage: measure.lua [--frameworks bare luxid lapis] [--workload public|writes|both] "
        .. "[--database sqlite|postgres] [--connections N ...] [--seconds N] [--warmup N] [--repeats N] [--port N]")
    specified[key] = true
    index = index + 1
    local values, seen = {}, {}
    repeat
        local value = assert(arg[index], "missing value for --" .. key)
        if choices[key] then
            assert(choices[key][value], "invalid --" .. key .. " value: " .. value)
        else
            value = positive(value)
        end
        assert(not seen[value], "duplicate value for --" .. key)
        seen[value] = true
        values[#values + 1] = value
        index = index + 1
    until type(settings[key]) ~= "table" or not arg[index] or arg[index]:match("^%-%-")
    settings[key] = type(settings[key]) == "table" and values or values[1]
end
assert(settings.port <= 65535, "invalid port")
if settings.database == "postgres" and settings.workload ~= "public" and not specified.connections then
    settings.connections = { 1, 8, 16, 30 }
end

local runnable = false
for _, framework in ipairs(settings.frameworks) do
    if framework ~= "bare" or settings.workload ~= "writes" then runnable = true end
    assert(framework ~= "lapis" or settings.workload == "public" or settings.database == "postgres",
        "the Lapis write workload uses PostgreSQL")
end
assert(runnable, "bare provides the public JSON baseline")

local function emit(record, values)
    values.record = record
    print(json.encode(values))
    io.flush()
end

local function launch(framework, directory)
    local init, handler
    if framework == "luxid" then
        init = 'require("benchmarks.release.application"); require("luxid.runtime.openresty")'
        handler = 'require("luxid.runtime.openresty").serve(require("benchmarks.release.application"))'
    elseif framework == "lapis" then
        init = [[require("lapis.config")("development", {
            logging = {requests = false, queries = false, server = false}
        }); require("lapis"); require("benchmarks.release.lapis_app")]]
        handler = 'require("lapis").serve("benchmarks.release.lapis_app")'
    else
        init = 'require("cjson")'
        handler = [[if ngx.var.uri == "/issues/1" then
            ngx.print(require("cjson").encode({id=1,title="First issue"}))
        else
            ngx.status=404
            ngx.print('{"error":"Issue not found"}')
        end]]
    end
    return Host.nginx(directory, root, settings.port, 1, init, handler)
end

local function preflight(workload)
    local port = settings.port
    local status, issue = Host.request(port, "GET", "/issues/1")
    assert(status == 200 and Host.equal(issue, {id = 1, title = "First issue"}))
    assert(Host.request(port, "GET", "/issues/2") == 404)
    if workload == "writes" then
        local before = tonumber(Host.sql("SELECT count(*) FROM issues"))
        local token = assert(os.getenv("LUXID_WRITE_TOKEN"))
        assert(Host.request(port, "POST", "/issues", {title = "x"}) == 401)
        assert(Host.request(port, "POST", "/issues", {title = " "}, token) == 422)
        status, issue = Host.request(port, "POST", "/issues", {title = "Benchmark issue"}, token)
        assert(status == 201 and type(issue.id) == "number"
            and Host.equal(issue, {id = issue.id, title = "Benchmark issue", status = "open"}))
        assert(tonumber(Host.sql("SELECT count(*) FROM issues")) == before + 1)
    end
end

local function median(values)
    table.sort(values)
    local middle = math.floor(#values / 2)
    if #values % 2 == 1 then return values[middle + 1] end
    return (values[middle] + values[middle + 1]) / 2
end

local function summarize(groups)
    local medians = {}
    for _, framework in ipairs(settings.frameworks) do
        medians[framework] = {}
        for _, workload in ipairs({ "public", "writes" }) do
            local highest
            medians[framework][workload] = {}
            for _, level in ipairs(settings.connections) do
                local key = table.concat({ framework, workload, level }, "/")
                local samples = groups[key] or {}
                if #samples == settings.repeats then
                    local rates, latencies = {}, {}
                    for i, sample in ipairs(samples) do
                        rates[i], latencies[i] = sample.requests_per_second, sample.p99_ms
                    end
                    local result = {
                        framework = framework, workload = workload, connections = level,
                        requests_per_second = median(rates), p99_ms = median(latencies),
                    }
                    medians[framework][workload][level] = result
                    emit("median", result)
                    if not highest or result.requests_per_second > highest.requests_per_second then highest = result end
                end
            end
            if highest then emit("highest_valid_tested", highest) end
        end
    end
    for _, level in ipairs(settings.connections) do
        local bare = medians.bare and medians.bare.public[level]
        local luxid = medians.luxid and medians.luxid.public[level]
        if bare and luxid then
            local ratio = luxid.requests_per_second / bare.requests_per_second
            emit("bare_comparison", {
                connections = level, throughput_ratio = ratio, throughput_target_met = ratio >= 0.9,
                bare_p99_ms = bare.p99_ms, luxid_p99_ms = luxid.p99_ms,
            })
        end
    end
end

local function measure(directory, binary)
    local groups, failed = {}, false
    for repetition = 1, settings.repeats do
        for shift = 0, #settings.frameworks - 1 do
            local framework = settings.frameworks[(repetition + shift - 1) % #settings.frameworks + 1]
            if framework ~= "bare" or settings.workload ~= "writes" then
                Host.server(launch(framework, directory), root, directory, settings.port, "/issues/1", function(pid)
                    for _, workload in ipairs({ "public", "writes" }) do
                        local write = workload == "writes"
                        if (settings.workload == workload or settings.workload == "both") and (not write or framework ~= "bare") then
                            preflight(workload)
                            for _, level in ipairs(settings.connections) do
                                for _, phase in ipairs({ "warmup", "sample" }) do
                                    if write then
                                        Host.sql(settings.database == "sqlite" and "DELETE FROM issues" or "TRUNCATE issues RESTART IDENTITY")
                                    end
                                    local path = write and "/issues" or "/issues/1"
                                    local command = { binary, "--url", "http://127.0.0.1:" .. settings.port .. path,
                                        "--connections", level, "--duration", phase == "warmup" and settings.warmup or settings.seconds }
                                    if write then command[#command + 1] = "--write" end
                                    local result = json.decode(Support.run(command))
                                    local rows = write and tonumber(Host.sql("SELECT count(*) FROM issues")) or json.null
                                    local valid = result.errors == 0 and result.successes > 0 and (not write or rows == result.successes)
                                    failed = failed or not valid
                                    result.framework, result.workload, result["repeat"] = framework, workload, repetition
                                    result.worker_rss_kib = assert(tonumber(Support.run({ "ps", "-o", "rss=", "-p", pid })))
                                    result.persisted_rows, result.valid = rows, valid
                                    emit(phase, result)
                                    if phase == "sample" and valid then
                                        local key = table.concat({ framework, workload, level }, "/")
                                        groups[key] = groups[key] or {}
                                        table.insert(groups[key], result)
                                    end
                                end
                            end
                        end
                    end
                end)
            end
        end
    end
    summarize(groups)
    assert(not failed, "At least one batch had errors or mismatched rows; see sample records")
end

local function versions(directory)
    local files, address_space = Support.limits()
    local metadata = {
        settings = settings, platform = Support.run({ "uname", "-srm" }), arch = Support.run({ "uname", "-m" }),
        rust = Support.run({ "rustc", "--version" }), luxid = Support.run({ root .. "/bin/luxid", "--version" }),
        luajit = Support.run({ "luajit", "-v" }), file_descriptor_limits = files, address_space_limits = address_space,
    }
    local version_file = directory .. "/openresty-version"
    Support.run({ "openresty", "-v" }, { stderr = version_file })
    metadata.openresty = Support.read(version_file):gsub("%s+$", "")
    if jit.os == "OSX" then
        metadata.cpu_count = tonumber(Support.run({ "sysctl", "-n", "hw.logicalcpu" }))
        metadata.cpu_model = Support.run({ "sysctl", "-n", "machdep.cpu.brand_string" })
    else
        metadata.cpu_count = tonumber(Support.run({ "getconf", "_NPROCESSORS_ONLN" }))
        local ok, info = pcall(Support.read, "/proc/cpuinfo")
        metadata.cpu_model = ok and info:match("model name%s*:%s*([^\n]+)") or "unavailable"
    end
    for _, framework in ipairs(settings.frameworks) do
        if framework == "lapis" then
            metadata.lapis = Support.run({ "luarocks", "--lua-version=5.1", "show", "lapis", "--mversion" })
        end
    end
    emit("environment", metadata)
end

Support.temp(function(directory)
    local binary = Support.load_binary()
    versions(directory)
    Support.env({ LAPIS_ENVIRONMENT = "development" }, function()
        if settings.workload == "public" then
            measure(directory, binary)
            return
        end
        Host.database(settings.database, directory, function()
            Support.run({ root .. "/bin/luxid", "migrate" })
            local token = Support.run({ "luajit", "-e", [[
                local user = require("examples.users.model"):create({name="Benchmark"})
                print(require("luxid.auth.auth").issue(user.id))
            ]] })
            local query = settings.database == "postgres" and "SELECT version()" or "SELECT sqlite_version()"
            emit("database", { backend = settings.database, version = Host.sql(query) })
            Support.env({ LUXID_WRITE_TOKEN = token }, function() measure(directory, binary) end)
        end)
    end)
end)
