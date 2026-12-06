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
end
