local ffi = require("ffi")
ffi.cdef[[int open(const char *, int, ...); int flock(int, int); int symlink(const char *, const char *);]]
local source = arg[1]
local function quote(path)
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

local function run(command)
    assert(os.execute(command) == 0, "upgrade failed: " .. command)
end

local function link(target, path)
    assert(ffi.C.symlink(target, path) == 0, "cannot create " .. path)
end

local function exists(path)
    return os.execute("test -e " .. quote(path) .. " || test -L " .. quote(path)) == 0
end

local function managed(path)
    return os.execute("test \"$(readlink " .. path .. ")\" = .luxid/current/" .. path) == 0
end
