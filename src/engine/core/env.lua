local ffi = require("ffi")
ffi.cdef[[int setenv(const char *, const char *, int);]]

local Env = {}

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end
