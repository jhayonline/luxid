local Scope = {}
local main = {}
local active = setmetatable({}, { __mode = "k" })

function Scope.get(name)
    local services = active[coroutine.running() or main]
    return services and services[name]
end

local function pack(...)
    return { n = select("#", ...), ... }
end

function Scope.run(fakes, work)
    local owner = coroutine.running() or main
    local previous = active[owner]
    local services = {}
    for name, fake in pairs(previous or {}) do services[name] = fake end
    for name, fake in pairs(fakes) do services[name] = fake end
    active[owner] = services
    local result = pack(pcall(work, services))
    active[owner] = previous
    if not result[1] then error(result[2], 0) end
    return unpack(result, 2, result.n)
end

return Scope
