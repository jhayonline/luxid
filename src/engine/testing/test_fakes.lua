local Scope = require("engine.testing.test_scope")
local Fakes = {}

local function mail()
    local sent = {}
    return {
        sent = sent,
        send = function(options, recipients)
end
}
end
