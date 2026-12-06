local Repl = {}

local function pack(...)
    return { n = select("#", ...), ... }
end
