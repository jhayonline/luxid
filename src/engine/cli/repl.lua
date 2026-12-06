local Repl = {}

local function pack(...)
    return { n = select("#", ...), ... }
end

local function inspect(value, depth, seen)
    local kind = type(value)
    if kind == "string" then return string.format("%q", value) end
    if kind ~= "table" then return tostring(value) end
    if seen[value] then return "<cycle>" end
    if depth >= 4 then return "{...}" end
end
