local Database = require("engine.database.database")
local Jobs = { handlers = {} }
local active_job

local function file_for(name)
    if type(name) == "string" and #name <= 100 and name:match("^[a-z][a-z0-9_]*$") then
        return "src/jobs/" .. name .. ".lua"
    end
end

function Jobs.generate(name)
    local path = assert(file_for(name), "expected a job name such as send_receipt (lowercase letters, digits, and underscores)")
    local project = require("engine.core.project")
    local application = project.application_path()
    local app = assert(io.open(application, "r"), "run luxid gen job from the application root")
    app:close()
    app = project.load()
    assert(os.execute("mkdir -p src/jobs") == 0, "cannot create src/jobs")
    local ffi = require("ffi")
    ffi.cdef[[int open(const char *, int, ...); int flock(int, int); int close(int);]]
    local lock = ffi.C.open("src/jobs", 0)
    assert(lock >= 0, "cannot open src/jobs")
    local written_path
    local ok, migration, created = pcall(function()
        assert(ffi.C.flock(lock, 2) == 0, "cannot lock src/jobs")
        assert(os.execute("test ! -e " .. path .. " && test ! -L " .. path) == 0, "file already exists: " .. path)
        local file = assert(io.open(path, "w"))
        written_path = path
        local written, write_error = file:write("return function(payload)\nend\n")
        local closed, close_error = file:close()
        assert(written and closed, write_error or close_error)
        if not app.migrations or #app.migrations == 0 then
            return Jobs.install(app.migrations_dir)
        end
    end)
    if not ok and written_path then os.remove(written_path) end
    ffi.C.close(lock)
    if not ok then error(migration, 0) end
    return path, migration, created
end

local function valid_name(value, label)
    assert(type(value) == "string" and #value <= 100 and value:match("^[a-z][a-z0-9_.-]*$"),
        "expected " .. label .. " to be a lowercase job name")
    return value
end

function Jobs.register(name, handler)
    valid_name(name, "job name")
    assert(type(handler) == "function", "expected a job handler function")
    assert(not Jobs.handlers[name], "job handler already registered: " .. name)
    Jobs.handlers[name] = handler
end

function Jobs.handler(name)
    if Jobs.handlers[name] then return Jobs.handlers[name] end
    local path = file_for(name)
    if not path then return nil, "no handler registered for job " .. tostring(name) end
    local chunk, load_error = loadfile(path)
    if not chunk then return nil, "could not load job handler from " .. path .. ": " .. load_error end
    local ok, handler = xpcall(chunk, debug.traceback)
    if not ok then return nil, "could not load job handler from " .. path .. ": " .. handler end
    if type(handler) ~= "function" then return nil, path .. " must return a job handler function" end
    Jobs.handlers[name] = handler
    return handler
end

---@param name string
---@param payload? table
---@param options? Luxid.JobOptions
---@return integer
function Jobs.push(name, payload, options)
    valid_name(name, "job name")
    options = options or {}
    assert(type(options) == "table", "job options must be a table")
    payload = payload or {}
    assert(type(payload) == "table", "job payload must be a table")
    local queue = options.queue or "default"
    valid_name(queue, "queue name")
    local attempts = options.attempts or 5
    local delay = options.delay or 0
    assert(type(attempts) == "number" and attempts >= 1 and attempts <= 100 and attempts == math.floor(attempts),
        "job attempts must be an integer from 1 to 100")
    assert(type(delay) == "number" and delay >= 0 and delay <= 31536000 and delay == math.floor(delay),
        "job delay must be a whole number from 0 to 31536000 seconds")
    local json = require("cjson.safe")
    local encoded, encode_error = json.encode(payload)
    assert(encoded, "job payload must be JSON-compatible: " .. tostring(encode_error))
    local scope = package.loaded["engine.testing.test_scope"]
    local fake = scope and scope.get("jobs")
    if fake then return fake.push(name, json.decode(encoded), queue, attempts, delay) end
    local now = os.time()
    local sql = "INSERT INTO luxid_jobs (queue, name, payload, attempts, max_attempts, available_at, created_at) "
        .. "VALUES ($1, $2, $3, 0, $4, $5, $6)"
    if not Database.mysql then sql = sql .. " RETURNING id" end
    local result = Database.query(sql, queue, name, encoded, attempts, now + delay, now)
    local id = Database.mysql and tonumber(result.insert_id) or result[1] and result[1].id
    assert(id, "database did not return a job ID")
    return id
end

function Jobs.install(migrations_dir)
    local source = [[local migration = {}

---@param schema Luxid.Schema
function migration.up(schema)
    schema:create_table("luxid_jobs", function(columns)
        columns:id()
        columns:string("queue", 100)
        columns:string("name", 100)
        columns:text("payload")
        columns:integer("attempts"):default(0)
        columns:integer("max_attempts"):default(5)
        columns:bigint("available_at")
        columns:bigint("reserved_at"):nullable()
        columns:string("reservation_token", 64):nullable()
        columns:bigint("failed_at"):nullable()
        columns:text("last_error"):nullable()
        columns:bigint("created_at")
    end)
    schema:create_index("luxid_jobs", { "queue", "available_at" }, { name = "index_luxid_jobs_queue_available" })
    schema:create_index("luxid_jobs", { "reserved_at" }, { name = "index_luxid_jobs_reserved_at" })
end

---@param schema Luxid.Schema
function migration.down(schema)
    schema:drop_index("index_luxid_jobs_reserved_at", "luxid_jobs")
    schema:drop_index("index_luxid_jobs_queue_available", "luxid_jobs")
    schema:drop_table("luxid_jobs")
end

return migration
]]
    return require("engine.database.migrations.migration_files").ensure(migrations_dir, "create_luxid_jobs", source)
end

function Jobs.claim(queue, lease_seconds)
    local now = os.time()
    return Database.transaction(function(execute)
        local lock = (Database.sqlite and "") or " FOR UPDATE SKIP LOCKED"
        local rows = execute(
            "SELECT id, name, payload, attempts, max_attempts FROM luxid_jobs "
                .. "WHERE queue = $1 AND available_at <= $2 AND failed_at IS NULL "
                .. "AND (reserved_at IS NULL OR reserved_at <= $3) ORDER BY id LIMIT 1" .. lock,
            queue, now, now - lease_seconds
        )
        local row = rows[1]
        if not row then return nil end
        local token = string.format("%x-%08x-%s", now, math.random(0, 2147483647), tostring({}):match("0x(%x+)") or "worker")
        execute("UPDATE luxid_jobs SET reserved_at = $1, reservation_token = $2, attempts = attempts + 1 WHERE id = $3",
            now, token, row.id)
        row.attempts = tonumber(row.attempts) + 1
        row.max_attempts = tonumber(row.max_attempts)
        row.reservation_token = token
        return row
    end)
end

function Jobs.start(job)
    active_job = job
end

function Jobs.heartbeat()
    assert(active_job, "heartbeat can only be called while a job handler is running")
    local now = os.time()
    Database.query("UPDATE luxid_jobs SET reserved_at = $1 WHERE id = $2 AND reservation_token = $3",
        now, active_job.id, active_job.reservation_token)
    return true
end

function Jobs.complete(job)
    return Database.transaction(function(execute)
        if not execute("SELECT id FROM luxid_jobs WHERE id = $1 AND reservation_token = $2" ..
            (Database.sqlite and "" or " FOR UPDATE"), job.id, job.reservation_token)[1] then
            return false
        end
        execute("DELETE FROM luxid_jobs WHERE id = $1", job.id)
        return true
    end)
end

function Jobs.fail(job, failure, backoff)
    local now = os.time()
    local message = tostring(failure):sub(1, 4000)
    if job.attempts >= job.max_attempts then
        Database.query("UPDATE luxid_jobs SET failed_at = $1, reserved_at = NULL, reservation_token = NULL, "
            .. "last_error = $2 WHERE id = $3 AND reservation_token = $4", now, message, job.id, job.reservation_token)
        return true
    end
    local delay = math.min(backoff * (2 ^ (job.attempts - 1)), 3600)
    Database.query("UPDATE luxid_jobs SET available_at = $1, reserved_at = NULL, reservation_token = NULL, "
        .. "last_error = $2 WHERE id = $3 AND reservation_token = $4",
        now + delay, message, job.id, job.reservation_token)
    return false
end

function Jobs.failed(limit)
    limit = limit or 20
    assert(type(limit) == "number" and limit >= 1 and limit <= 100 and limit == math.floor(limit),
        "failed job limit must be an integer from 1 to 100")
    return Database.query("SELECT id, queue, name, attempts, last_error, failed_at FROM luxid_jobs "
        .. "WHERE failed_at IS NOT NULL ORDER BY failed_at DESC, id DESC LIMIT " .. tostring(limit))
end

function Jobs.retry(id)
    assert(type(id) == "number" and id >= 1 and id == math.floor(id), "expected a positive job id")
    return Database.transaction(function(execute)
        local lock = Database.sqlite and "" or " FOR UPDATE"
        if not execute("SELECT id FROM luxid_jobs WHERE id = $1 AND failed_at IS NOT NULL" .. lock, id)[1] then
            return false
        end
        execute("UPDATE luxid_jobs SET attempts = 0, available_at = $1, reserved_at = NULL, reservation_token = NULL, "
            .. "failed_at = NULL, last_error = NULL WHERE id = $2", os.time(), id)
        return true
    end)
end

return Jobs
