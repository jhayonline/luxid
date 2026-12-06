local Database = require("engine.database.database")
local Schema = require("engine.database.schema")

local Migrations = {}

local function ordered_modules(modules)
    if type(modules) == "string" then modules = require("engine.database.migrations.migration_files").discover(modules) end
    local ordered = {}
    for index, module in ipairs(modules) do
        ordered[index] = module
    end
    table.sort(ordered)
    return ordered
end

local function applied_migrations(execute, ordered)
    local order = Database.sqlite and "name" or Database.mysql and "BINARY name" or 'name COLLATE "C"'
    local applied = execute("SELECT name FROM luxid_migrations ORDER BY " .. order)
    for index, row in ipairs(applied) do
        assert(row.name == ordered[index], "migration history differs at " .. row.name)
    end
    return applied
end

local function pending_migrations(ordered)
    if #ordered == 0 then return 0 end
    local history_table
    local connect = Database.with_connection
    if Database.sqlite then
        local path = Database.sqlite_path
        if path == ":memory:" then return #ordered end
        local file, err, code = io.open(path, "rb")
        if code == 2 then return #ordered end
        assert(file, err)
        file:close()
        local sqlite = require("engine.database.drivers.sqlite")
        connect = function(work) return sqlite.read_only(path, work) end
        history_table = "SELECT 1 AS present FROM sqlite_master WHERE type = 'table' AND name = 'luxid_migrations'"
    elseif Database.mysql then
        history_table = "SELECT 1 AS present FROM information_schema.tables WHERE table_schema = DATABASE() "
            .. "AND table_name = 'luxid_migrations' AND table_type = 'BASE TABLE'"
    else
        history_table = "SELECT 1 AS present WHERE to_regclass('luxid_migrations') IS NOT NULL"
    end
    return connect(function(connection)
        local function execute(sql)
            return Database.query_connection(connection, sql)
        end
        if not execute(history_table)[1] then return #ordered end
        return #ordered - #applied_migrations(execute, ordered)
    end)
end

local function warn_pending(app)
    local modules = app.migrations and #app.migrations > 0 and app.migrations or app.migrations_dir
    local count = pending_migrations(ordered_modules(modules))
    if count > 0 then
        local noun = count == 1 and "migration" or "migrations"
        io.stderr:write(string.format("Luxid found %d unapplied %s. Run `luxid migrate` from the app root.\n",
            count, noun))
    end
end

function Migrations.check_on_start(app)
    local scheduled, err = ngx.timer.at(0, function(premature)
        if premature then return end
        local ok, failure = pcall(warn_pending, app)
        if not ok then
            io.stderr:write("Luxid could not check migration status: ", tostring(failure):match("^[^\r\n]*"), "\n")
        end
    end)
    if not scheduled then
        io.stderr:write("Luxid could not schedule the migration check: ", tostring(err), "\n")
    end
end

function Migrations.run(modules, direction)
    assert(direction == "up" or direction == "down", "expected up or down")
    local ordered = ordered_modules(modules)
    local function run(execute)
        if not Database.sqlite and not Database.mysql then execute("SELECT pg_advisory_xact_lock(1280661577, 1)") end
        local table_sql = Database.mysql
            and "CREATE TABLE IF NOT EXISTS luxid_migrations (name varchar(255) PRIMARY KEY) ENGINE=InnoDB"
            or "CREATE TABLE IF NOT EXISTS luxid_migrations (name text PRIMARY KEY)"
        execute(table_sql)
        local applied = applied_migrations(execute, ordered)

        local schema = Schema.new(execute)
        if direction == "down" then
            if #applied == 0 then return 0 end
            local name = applied[#applied].name
            require(name).down(schema)
            execute("DELETE FROM luxid_migrations WHERE name = $1", name)
            return 1
        end

        for index = #applied + 1, #ordered do
            local name = ordered[index]
            require(name).up(schema)
            execute("INSERT INTO luxid_migrations (name) VALUES ($1)", name)
        end
        return #ordered - #applied
    end
    if not Database.mysql then return Database.transaction(run) end
    return Database.with_connection(function(connection)
        local function execute(sql, ...)
            return Database.query_connection(connection, sql, ...)
        end
        local lock = execute("SELECT GET_LOCK($1, $2) AS acquired", "luxid:migrations", 10)[1]
        assert(tonumber(lock.acquired) == 1, "could not acquire the MySQL migration lock")
        local ok, result = xpcall(run, debug.traceback, execute)
        local released, release_error = pcall(execute, "SELECT RELEASE_LOCK($1)", "luxid:migrations")
        assert(released, release_error)
        if not ok then error(result, 0) end
        return result
    end)
end

return Migrations
