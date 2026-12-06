local Scope = {}
local main = {}
local active = setmetatable({}, { __mode = "k" })

function Scope.get(name)
    local services = active[coroutine.running() or main]
    return services and services[name]
end
