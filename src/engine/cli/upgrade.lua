local ffi = require("ffi")
ffi.cdef[[int open(const char *, int, ...); int flock(int, int); int symlink(const char *, const char *);]]
local source = arg[1]
local function quote(path)
    return "'" .. path:gsub("'", "'\\''") .. "'"
end

local function run(command)
    assert(os.execute(command) == 0, "upgrade failed: " .. command)
end
