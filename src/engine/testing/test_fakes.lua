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
