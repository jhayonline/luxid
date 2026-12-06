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
