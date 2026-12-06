local ffi = require("ffi")
ffi.cdef[[int setenv(const char *, const char *, int);]]

local Env = {}

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

local function value_from(raw, path, line_number)
    raw = trim(raw)
    local quote = raw:sub(1, 1)
    if quote == "'" or quote == '"' then
        local close, index = nil, 2
        while index <= #raw do
            local character = raw:sub(index, index)
            if quote == '"' and character == "\\" then
                index = index + 2
            elseif character == quote then
                close = index
end
end
end
end
