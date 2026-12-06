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
                break
            else
                index = index + 1
            end
        end
        if not close or trim(raw:sub(close + 1)) ~= "" then
            error(string.format("%s:%d: unclosed or trailing text after quoted value", path, line_number), 0)
        end
        local value = raw:sub(2, close - 1)
        if quote == '"' then
            value = value:gsub("\\([\\\"nrt])", function(escaped)
                local escapes = { ["\\"] = "\\", ['"'] = '"', n = "\n", r = "\r", t = "\t" }
                return escapes[escaped]
            end)
        end
        return value
    end
    raw = raw:gsub("%s+#.*$", "")
    return trim(raw)
end
