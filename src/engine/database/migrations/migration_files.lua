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

local function scan(path)
    local command = "cd './" .. path .. "' || exit 1; test -r . && test -x . || exit 1; "
        .. [[for f in [0-9]*.lua; do if test -f "$f"; then printf '%s\0' "$f"; fi; done;]]
    local pipe = assert(io.popen(command .. [[ test -r . && printf 'done']], "r"))
    local output = pipe:read("*a")
    pipe:close()
    assert(output:sub(-4) == "done", "cannot read migration directory: " .. path)

    local modules, slots = {}, {}
    local latest = ""
    for file in output:gmatch("([^%z]+)%z") do
        local slot, name = file:match("^(%d%d%d%d%d%d%d%d_%d%d%d)_([a-z][a-z0-9_]*)%.lua$")
        assert(slot, "invalid migration filename: " .. file)
        assert(not slots[slot], "duplicate migration number: " .. slot)
        slots[slot] = true
        if slot > latest then latest = slot end
        modules[#modules + 1] = path:gsub("/", ".") .. "." .. slot .. "_" .. name
    end
    table.sort(modules)
    return modules, latest
end

function Files.discover(path)
    local modules = scan(directory(path))
    return modules
end
