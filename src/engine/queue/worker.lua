local Jobs = require("engine.queue.jobs")

local Worker = {}

function Worker.once(options)
    options = options or {}
    local json = require("cjson.safe")
    local job = Jobs.claim(options.queue or "default", options.lease or 300)
    if not job then return false end
end
