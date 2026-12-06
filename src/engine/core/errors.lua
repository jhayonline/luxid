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
end
