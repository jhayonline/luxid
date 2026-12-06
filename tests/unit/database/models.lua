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

package.loaded.pgmoon = {
    new = function(options)
        connections = connections + 1
        assert(options.pool_size == 10 and options.backlog == 20)
        return {
            NULL = null,
            connect = function() return true end,
            settimeout = function(_, timeout) assert(timeout == 5000) end,
            disconnect = function() closed = closed + 1 end,
            query = function(_, sql, ...)
                local entry = assert(table.remove(expected, 1), sql)
                if type(entry.sql) == "function" then
end
end
}
end
}
