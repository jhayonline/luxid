local socket = require("socket")
local json = require("cjson")
local Support = require("benchmarks.support")
local Host = {}
local root = Support.root

function Host.database(kind, directory, work)
    if kind == "sqlite" then
        local path = directory .. "/database.sqlite"
        return Support.env({ LUXID_DATABASE = "sqlite", LUXID_SQLITE_PATH = path }, function()
            assert(Host.sql("PRAGMA journal_mode=WAL") == "wal")
            return work()
        end)
    end
    local suffix = assert(directory:match("%.([%w]+)$")):lower()
    local name = "luxid_release_" .. suffix
    return Support.env({
        LUXID_DATABASE = "postgres", LUXID_SQLITE_PATH = false, PGDATABASE = name,
        PGHOST = os.getenv("PGHOST") or "127.0.0.1", PGUSER = os.getenv("PGUSER") or Support.run({ "id", "-un" }),
    }, function()
        Support.run({ "createdb", "--no-password", "--maintenance-db=postgres", name })
        return Support.scope(work, function()
            Support.run({ "dropdb", "--no-password", "--maintenance-db=postgres", name })
        end)
    end)
end

function Host.sql(query)
    local database = require("luxid.database.database")
    database.configure()
    local rows = database.query(query)
    if type(rows) == "table" and rows[1] then
        local _, value = next(rows[1])
        return value
    end
end

function Host.connect(port, timeout)
    local connection = assert(socket.tcp())
    connection:settimeout(timeout or 10)
    local ok, err = connection:connect("127.0.0.1", port)
    if not ok then connection:close(); error(err, 0) end
    assert(connection:setoption("tcp-nodelay", true))
    return connection
end

function Host.send(connection, method, path, body, token, content_type)
    local head = method .. " " .. path .. " HTTP/1.1\r\nHost: 127.0.0.1\r\n"
    if token then head = head .. "Authorization: Bearer " .. token .. "\r\n" end
    if body ~= nil then
        if type(body) == "table" then body = json.encode(body) end
        head = head .. "Content-Type: " .. (content_type or "application/json") .. "\r\n"
            .. "Content-Length: " .. #body .. "\r\n"
    end
    assert(connection:send(head .. "\r\n" .. (body or "")))
end

function Host.receive(connection)
    local status = assert(tonumber(assert(connection:receive("*l")):match("^HTTP/%d%.%d (%d%d%d)")))
    local headers = {}
    local line = assert(connection:receive("*l"))
    while line ~= "" do
        local key, value = line:match("^([^:]+):%s*(.-)%s*$")
        assert(key, line)
        headers[key:lower()] = value
        line = assert(connection:receive("*l"))
    end
    local body = ""
    if headers["transfer-encoding"] == "chunked" then
        local parts = {}
        while true do
            local size = assert(tonumber(assert(connection:receive("*l")):match("^%x+"), 16))
            if size == 0 then
                repeat line = assert(connection:receive("*l")) until line == ""
                break
            end
            parts[#parts + 1] = assert(connection:receive(size))
            assert(connection:receive(2) == "\r\n")
        end
        body = table.concat(parts)
    elseif tonumber(headers["content-length"] or "0") > 0 then
        body = assert(connection:receive(tonumber(headers["content-length"])))
    end
    return status, #body > 0 and json.decode(body) or nil, headers
end

function Host.request(port, method, path, body, token, content_type)
    local connection = Host.connect(port)
    local ok, status, response, headers = pcall(function()
        Host.send(connection, method, path, body, token, content_type)
        return Host.receive(connection)
    end)
    connection:close()
    if not ok then error(status, 0) end
    return status, response, headers
end

function Host.equal(left, right)
    if type(left) ~= "table" or type(right) ~= "table" then return left == right end
    for key, value in pairs(left) do
        if not Host.equal(value, right[key]) then return false end
    end
    for key in pairs(right) do
        if left[key] == nil then return false end
    end
    return true
end

function Host.server(command, cwd, directory, port, ready, work)
    assert(Support.free_port(port))
    local log = directory .. "/server.log"
    local process = Support.start(command, { cwd = cwd, output = log })
    return Support.scope(function()
        local deadline = Support.now() + 10
        repeat
            if process:poll() then error(Support.read(log):sub(-4000)) end
            if pcall(Host.request, port, "GET", ready) then
                return work(process.pid, log)
            end
            socket.sleep(0.1)
        until Support.now() >= deadline
        error("server did not become ready\n" .. Support.read(log):sub(-4000))
    end, function() process:stop() end)
end

function Host.nginx(directory, source, port, workers, init, handler)
    local prefix = Support.run({ "mktemp", "-d", directory .. "/nginx.XXXXXX" })
    Support.run({ "ln", "-s", source, prefix .. "/source" })
    Support.run({ "mkdir", prefix .. "/logs" })
    local config = Support.read(root .. "/config/openresty/serve.conf"):gsub("@PORT@", tostring(port))
        :gsub("@DOTENV_DIRECTIVES@", ""):gsub("@DOTENV_HTTP_DIRECTIVES@", "")
        :gsub("access_log /dev/stderr;", "access_log off;")
    if workers > 1 then
        config = config:gsub("master_process off;", "master_process on;")
            :gsub("worker_processes 1;", "worker_processes " .. workers .. ";")
            :gsub("default_type application/json;", "default_type application/json;\n        add_header X-Luxid-Worker $pid always;")
    end
    if init then
        config = config:gsub('require%("luxid%.core%.project"%).load%(%)%s+require%("luxid%.runtime%.openresty"%)',
            function() return init end, 1)
    end
    if handler then
        config = config:gsub('require%("luxid%.runtime%.openresty"%).serve%(require%("luxid%.core%.project"%).load%(%)%)',
            function() return handler end, 1)
    end
    Support.write(prefix .. "/nginx.conf", config)
    return { "openresty", "-e", "stderr", "-p", prefix .. "/", "-c", "nginx.conf" }
end

return Host
