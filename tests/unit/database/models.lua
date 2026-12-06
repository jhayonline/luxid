local Database = require("engine.database.database")
local Issue = require("examples.issues.model")
local app = require("examples.issues.application")
local Migrations = require("engine.database.migrations.migrations")

local expected = {}
local connections, closed = 0, 0
local null = {}
local function expect(sql, args, result)
    expected[#expected + 1] = { sql = sql, args = args or {}, result = result }
end
