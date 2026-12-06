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

local function upgrade()
    local lock = ffi.C.open(".", 0)
    assert(lock >= 0 and ffi.C.flock(lock, 2) == 0, "cannot lock app directory")
    for _, dir in ipairs({ ".luxid", ".luxid/releases", ".luxid/legacy" }) do
        assert(not exists(dir) or os.execute("test -d " .. dir .. " && test ! -L " .. dir) == 0,
            "unexpected framework storage path: " .. dir)
    end
    if exists(".luxid/current") then
end
end
