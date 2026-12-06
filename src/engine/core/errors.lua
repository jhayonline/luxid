local Rejection = require("engine.http.rejection")

local Errors = {}

local function explanation(message)
    local lower = message:lower()
    if lower:find("no such table", 1, true) or lower:find("relation ", 1, true) and lower:find("does not exist", 1, true)
        or lower:find("table ", 1, true) and lower:find("doesn't exist", 1, true) then
        return "Luxid reached the database, but the requested table does not exist.",
            "Create or update the table with a migration, then run luxid migrate."
    end
    if lower:find("no such column", 1, true) or lower:find("unknown column", 1, true) then
        return "The query refers to a database column that does not exist.",
            "Check the model field names and migrations, then run luxid migrate."
    end
    if lower:find("connection refused", 1, true) or lower:find("could not connect", 1, true)
        or lower:find("can't connect", 1, true) or lower:find("cannot connect", 1, true) then
        return "Luxid could not reach the database server.",
            "Start the database server and check the configured host and port. For local SQLite apps, check the database path instead."
    end
    if lower:find("role ", 1, true) and lower:find("does not exist", 1, true)
        or lower:find("unknown user", 1, true) or lower:find("access denied", 1, true)
        or lower:find("authentication failed", 1, true) or lower:find("password authentication failed", 1, true) then
        return "The database rejected Luxid's login details.",
            "Check the database user and password settings. PostgreSQL uses PGUSER and PGPASSWORD; MySQL uses MYSQLUSER and MYSQLPASSWORD."
    end
    if lower:find("database ", 1, true) and (lower:find("does not exist", 1, true) or lower:find("unknown database", 1, true)) then
        return "The configured database does not exist.",
            "Create the database or correct its name. PostgreSQL uses PGDATABASE; MySQL uses MYSQLDATABASE."
    end
    if lower:find("unable to open database file", 1, true) or lower:find("cannot open", 1, true) then
        return "Luxid could not open a required file or database path.",
            "Check that the parent directory exists and that your user can read and write there."
    end
    return "Luxid hit an unexpected error while handling this request.",
        "Use the detail and traceback below to locate the failing code. Fix the first error in the traceback, then retry the request."
end

function Errors.trace(err)
    if Rejection.is_response(err) then return err end
    local ok, message = pcall(tostring, err)
    if not ok then message = "Unprintable error" end
    if message:find("\nstack traceback:", 1, true) then return message end
    return debug.traceback(message, 2)
end

function Errors.internal(method, path, trace, environment)
    local message = method .. " " .. path .. ": " .. trace
    if ngx and ngx.log then
        ngx.log(ngx.ERR, message)
    else
        io.stderr:write(message, "\n")
    end
    local response = { status = 500, body = { error = "Internal server error" } }
    if environment == "development" then
        local detail = trace:match("^[^\n]+") or tostring(trace)
        local summary, hint = explanation(detail)
        response.body.message = summary
        response.body.detail = detail
        response.body.hint = hint
        response.body.traceback = trace
    end
    return response
end

return Errors
