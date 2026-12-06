local Scope = require("engine.testing.test_scope")
local Fakes = {}

local function mail()
    local sent = {}
    return {
        sent = sent,
        send = function(options, recipients)
            sent[#sent + 1] = {
                to = recipients,
                subject = options.subject,
                text = options.text,
                html = options.html,
            }
            return true
        end,
    }
end

local function jobs()
    local pushed = {}
    return {
        pushed = pushed,
        push = function(name, payload, queue, attempts, delay)
            local id = #pushed + 1
            pushed[id] = { id = id, name = name, payload = payload, queue = queue, attempts = attempts, delay = delay }
            return id
        end,
    }
end
