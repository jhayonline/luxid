local Mysql = {}

local function quote(null, value)
    if value == null then return "NULL" end
    if type(value) == "boolean" then return value and "1" or "0" end
    if type(value) == "number" then
        assert(value == value and value ~= math.huge and value ~= -math.huge, "expected a finite SQL number")
        return string.format("%.17g", value)
    end
    assert(type(value) == "string", "expected a SQL scalar value")
    return "CONVERT(X'" .. value:gsub(".", function(byte)
        return string.format("%02X", byte:byte())
    end) .. "' USING utf8mb4)"
end

local function interpolate(connection, null, sql, values)
    local output, index, state, used = {}, 1, "plain", {}
    while index <= #sql do
        local char = sql:sub(index, index)
        local next_char = sql:sub(index + 1, index + 1)
        if state == "plain" then
            if char == "'" or char == '"' or char == "`" then
                state = char
                output[#output + 1] = char
                index = index + 1
            elseif char == "-" and next_char == "-" then
                state = "line"
                output[#output + 1] = "--"
                index = index + 2
            elseif char == "#" then
                state = "line"
                output[#output + 1] = char
                index = index + 1
            elseif char == "/" and next_char == "*" then
                state = "block"
                output[#output + 1] = "/*"
                index = index + 2
            elseif char == "$" then
                local digits = sql:sub(index + 1):match("^(%d+)")
                if digits then
                    local slot = tonumber(digits)
                    assert(slot >= 1 and slot <= #values, "missing SQL parameter: " .. slot)
                    output[#output + 1] = quote(null, values[slot])
                    used[slot] = true
                    index = index + #digits + 1
                else
                    output[#output + 1] = char
                    index = index + 1
                end
            else
                output[#output + 1] = char
                index = index + 1
            end
        elseif state == "line" then
            output[#output + 1] = char
            index = index + 1
            if char == "\n" then state = "plain" end
        elseif state == "block" then
            output[#output + 1] = char
            index = index + 1
            if char == "*" and next_char == "/" then
                output[#output + 1] = "/"
                index = index + 1
                state = "plain"
            end
        else
            output[#output + 1] = char
            index = index + 1
            if char == "\\" and state ~= "`" and index <= #sql then
                output[#output + 1] = sql:sub(index, index)
                index = index + 1
            elseif char == state then
                if sql:sub(index, index) == state then
                    output[#output + 1] = state
                    index = index + 1
                else
                    state = "plain"
                end
            end
        end
    end
    for slot = 1, #values do assert(used[slot], "unused SQL parameter: " .. slot) end
    return table.concat(output)
end

local function rows_from_cursor(cursor)
    local rows = {}
    local row = cursor:fetch({}, "a")
    while row do
        rows[#rows + 1] = row
        row = cursor:fetch({}, "a")
    end
    local closed, err = cursor:close()
    assert(closed or err == "Cursor is already closed", err)
    return rows
end

function Mysql.query(connection, null, sql, ...)
    local statement = interpolate(connection, null, sql, { ... })
    if connection.resty then
        local result, err = connection.raw:query(statement)
        assert(result, err)
        return result
    end
    local result, err = connection.raw:execute(statement)
    assert(result ~= nil, err)
    if type(result) == "number" then
        return { affected_rows = result, insert_id = connection.raw:getlastautoid() }
    end
    return rows_from_cursor(result)
end

local function options(database)
    return {
        host = os.getenv("MYSQLHOST") or "127.0.0.1",
        port = tonumber(os.getenv("MYSQLPORT") or "3306"),
        database = database or assert(os.getenv("MYSQLDATABASE"), "set MYSQLDATABASE for MySQL"),
        user = os.getenv("MYSQLUSER") or os.getenv("USER") or "root",
        password = os.getenv("MYSQLPASSWORD"),
        charset = "utf8mb4",
        pool_size = 10,
        backlog = 20,
    }
end

function Mysql.connected(work)
    local settings = options()
    if ngx then
        local driver = require("resty.mysql")
        local raw, err = driver:new()
        assert(raw, err)
        raw:set_timeout(5000)
        local ok, message = raw:connect(settings)
        assert(ok, message)
        local connection = { raw = raw, resty = true }
        local succeeded, result = xpcall(function() return work(connection) end, debug.traceback)
        if succeeded then
            local kept, keepalive_error = raw:set_keepalive(10000, 100)
            if not kept then raw:close(); error(keepalive_error, 0) end
            return result
        end
        pcall(raw.close, raw)
        error(result, 0)
    end

    local driver = require("luasql.mysql")
    local environment = assert(driver.mysql())
    local raw, err = environment:connect(settings.database, settings.user, settings.password,
        settings.host, settings.port)
    assert(raw, err)
    local connection = { raw = raw }
    local ok, result = xpcall(function() return work(connection) end, debug.traceback)
    if ok then
        assert(raw:close())
        assert(environment:close())
        return result
    end
    pcall(raw.close, raw)
    pcall(environment.close, environment)
    error(result, 0)
end

local function admin_connection()
    local settings = options("information_schema")
    local driver = require("luasql.mysql")
    local environment = assert(driver.mysql())
    local connection, err = environment:connect(settings.database, settings.user, settings.password,
        settings.host, settings.port)
    assert(connection, err)
    return environment, connection
end

function Mysql.create_database(name)
    assert(type(name) == "string" and name:match("^luxid_test_[a-zA-Z0-9_]+$"), "invalid test database name")
    local environment, connection = admin_connection()
    local result, err = connection:execute("CREATE DATABASE `" .. name .. "` CHARACTER SET utf8mb4")
    assert(result, err)
    assert(connection:close())
    assert(environment:close())
end

function Mysql.drop_database(name)
    assert(type(name) == "string" and name:match("^luxid_test_[a-zA-Z0-9_]+$"), "invalid test database name")
    local environment, connection = admin_connection()
    local result, err = connection:execute("DROP DATABASE `" .. name .. "`")
    assert(result, err)
    assert(connection:close())
    assert(environment:close())
end

return Mysql
