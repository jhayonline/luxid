local Files = {}

local template = [[local migration = {}

function migration.up(schema)
end

function migration.down(schema)
end

return migration
]]

local function directory(path)
    assert(type(path) == "string", "expected a migration directory")
    path = path:gsub("^%./", ""):gsub("/+$", "")
    assert(path:match("^[%w_][%w_/-]*$") and not path:find("//", 1, true),
        "expected a relative migration directory such as db/migrations")
    return path
end
