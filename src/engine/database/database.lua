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
end
end
