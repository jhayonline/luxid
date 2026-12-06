local Files = {}

local template = [[local migration = {}

---@param schema Luxid.Schema
function migration.up(schema)
end

---@param schema Luxid.Schema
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

local function next_slot(latest)
    local day = os.date("%Y%m%d")
    if latest == "" or latest:sub(1, 8) < day then return day .. "_001" end
    day = latest:sub(1, 8)
    local number = tonumber(latest:sub(10)) + 1
    if number <= 999 then return string.format("%s_%03d", day, number) end
    local tomorrow = os.time({ year = tonumber(day:sub(1, 4)), month = tonumber(day:sub(5, 6)),
        day = tonumber(day:sub(7, 8)) + 1, hour = 12 })
    return os.date("%Y%m%d_001", tomorrow)
end

local function generate(path, name, contents, reuse_existing)
    contents = contents or template
    path = directory(path)
    assert(type(name) == "string" and name:match("^[a-z][a-z0-9_]*$"), "expected a lowercase migration name")
    assert(os.execute("mkdir -p './" .. path .. "'") == 0, "cannot create migration directory: " .. path)

    local ffi = require("ffi")
    ffi.cdef[[
        int open(const char *, int, ...);
        int flock(int, int);
        int mkstemp(char *);
        long write(int, const void *, unsigned long);
        int close(int);
        int link(const char *, const char *);
    ]]
    local fd = ffi.C.open(path, 0)
    assert(fd >= 0, "cannot open migration directory: " .. path)
    local temporary, created
    local ok, result = pcall(function()
        assert(ffi.C.flock(fd, 2) == 0, "cannot lock migration directory: " .. path)
        local modules, latest = scan(path)
        if reuse_existing then
            for _, module in ipairs(modules) do
                local filename = module:match("([^.]+)$")
                if filename:match("^%d+_%d+_(.+)$") == name then return path .. "/" .. filename .. ".lua" end
            end
        end
        local filename = path .. "/" .. next_slot(latest) .. "_" .. name .. ".lua"
        local pattern = path .. "/.gen-XXXXXX"
        local buffer = ffi.new("char[?]", #pattern + 1, pattern)
        local out = ffi.C.mkstemp(buffer)
        assert(out >= 0, "cannot stage migration in " .. path)
        temporary = ffi.string(buffer)
        local written = ffi.C.write(out, contents, #contents)
        local closed = ffi.C.close(out)
        assert(written == #contents and closed == 0, "cannot write migration: " .. filename)
        assert(ffi.C.link(temporary, filename) == 0, "cannot publish migration: " .. filename)
        created = true
        return filename
    end)
    if temporary then os.remove(temporary) end
    ffi.C.close(fd)
    if not ok then error(result, 0) end
    return result, created == true
end

function Files.generate(path, name, contents)
    local filename = generate(path, name, contents, false)
    return filename
end

function Files.ensure(path, name, contents)
    return generate(path, name, contents, true)
end

return Files
