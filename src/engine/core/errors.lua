local Rejection = require("engine.http.rejection")

local Errors = {}

local function explanation(message)
    local lower = message:lower()
    if lower:find("no such table", 1, true) or lower:find("relation ", 1, true) and lower:find("does not exist", 1, true)
        or lower:find("table ", 1, true) and lower:find("doesn't exist", 1, true) then
        return "Luxid reached the database, but the requested table does not exist.",
            "Create or update the table with a migration, then run luxid migrate."
end
end
