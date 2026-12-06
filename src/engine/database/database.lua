local Errors = require("engine.core.errors")
local Database = { NULL = {} }
local sqlite
local mysql
local main = {}
local transactions = setmetatable({}, { __mode = "k" })

function Database.configure(configuration)
    configuration = configuration or {}
    local sqlite_path = os.getenv("LUXID_SQLITE_PATH")
    local driver = os.getenv("LUXID_DATABASE")
        or (sqlite_path and sqlite_path ~= "" and "sqlite")
        or configuration.driver or "postgres"
    assert(driver == "sqlite" or driver == "postgres" or driver == "mysql",
        "expected database driver sqlite, postgres, or mysql")
    Database.driver = driver
    Database.sqlite = driver == "sqlite"
    Database.mysql = driver == "mysql"
    Database.sqlite_path = Database.sqlite and ((sqlite_path and sqlite_path ~= "" and sqlite_path) or configuration.path)
    if Database.sqlite then
        assert(type(Database.sqlite_path) == "string" and Database.sqlite_path ~= "", "expected a SQLite database path")
        sqlite = require("engine.database.drivers.sqlite")
    else
        sqlite = nil
    end
    mysql = Database.mysql and require("engine.database.drivers.mysql")
end

Database.configure()

function Database.identifier(name)
    assert(type(name) == "string" and #name <= 63 and name:match("^[a-z_][a-z0-9_]*$"),
        "invalid database identifier: " .. tostring(name))
    local quote = Database.mysql and "`" or '"'
    return quote .. name .. quote
end

local function query(connection, sql, ...)
    if sqlite then return sqlite.query(connection, Database.NULL, sql, ...) end
    if mysql then return mysql.query(connection, Database.NULL, sql, ...) end
    local parameters = { ... }
    for index, value in ipairs(parameters) do
        if value == Database.NULL then parameters[index] = connection.NULL end
    end
    local rows, err = connection:query(sql, unpack(parameters, 1, select("#", ...)))
    assert(rows, err)
    return rows
end

local function connected(work)
    if sqlite then return sqlite.connected(Database.sqlite_path, work) end
    if mysql then return mysql.connected(work) end
    local driver = require("pgmoon")
    local connection = driver.new({
        database = os.getenv("PGDATABASE") or "luxid_dev",
        host = os.getenv("PGHOST") or "127.0.0.1",
        port = os.getenv("PGPORT") or "5432",
        user = os.getenv("PGUSER") or os.getenv("USER") or "postgres",
        password = os.getenv("PGPASSWORD"),
        pool_size = 10,
        backlog = 20,
    })
    connection:settimeout(5000)
    local ok, result = xpcall(function()
        assert(connection:connect())
        return work(connection)
    end, Errors.trace)
    if ok and ngx and ngx.socket and connection:keepalive() then
        return result
    end
    pcall(connection.disconnect, connection)
    if not ok then error(result, 0) end
    return result
end

Database.with_connection = connected

function Database.query(sql, ...)
    local execute = transactions[coroutine.running() or main]
    if execute then return execute(sql, ...) end
    local values = { ... }
    local count = select("#", ...)
    return connected(function(connection)
        return query(connection, sql, unpack(values, 1, count))
    end)
end

function Database.query_connection(connection, sql, ...)
    return query(connection, sql, ...)
end

function Database.transaction(work)
    local owner = coroutine.running() or main
    assert(not transactions[owner], "nested transactions are unsupported")
    return connected(function(connection)
        query(connection, sqlite and "BEGIN IMMEDIATE" or "BEGIN")
        local failed
        local function execute(sql, ...)
            local ok, result = xpcall(query, Errors.trace, connection, sql, ...)
            if not ok then
                failed = result
                error(result, 0)
            end
            return result
        end
        transactions[owner] = execute
        local ok, result = xpcall(work, Errors.trace, execute)
        transactions[owner] = nil
        if not ok or failed then
            query(connection, "ROLLBACK")
            error(failed or result, 0)
        end
        query(connection, "COMMIT")
        return result
    end)
end

return Database
