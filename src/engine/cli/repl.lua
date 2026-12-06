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

    seen[value] = true
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(left, right)
        if type(left) == type(right) then return tostring(left) < tostring(right) end
        return type(left) < type(right)
    end)

    local entries = {}
    for index = 1, math.min(#keys, 50) do
        local key = keys[index]
        local label = type(key) == "string" and key:match("^[%a_][%w_]*$") and key
            or "[" .. inspect(key, depth + 1, seen) .. "]"
        entries[#entries + 1] = string.rep("  ", depth + 1) .. label .. " = " .. inspect(value[key], depth + 1, seen)
    end
    if #keys > 50 then entries[#entries + 1] = string.rep("  ", depth + 1) .. "..." end
    seen[value] = nil
    if #entries == 0 then return "{}" end
    return "{\n" .. table.concat(entries, ",\n") .. "\n" .. string.rep("  ", depth) .. "}"
end
