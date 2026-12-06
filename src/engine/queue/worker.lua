local Jobs = require("engine.queue.jobs")

local Worker = {}

function Worker.once(options)
    options = options or {}
    local json = require("cjson.safe")
    local job = Jobs.claim(options.queue or "default", options.lease or 300)
    if not job then return false end
    local payload, decode_error = json.decode(job.payload)
    local ok, failure
    if type(payload) ~= "table" then
        ok, failure = false, "job payload is invalid JSON: " .. tostring(decode_error)
    else
        local handler, handler_error = Jobs.handler(job.name)
        if handler then
            Jobs.start(job)
            ok, failure = xpcall(handler, debug.traceback, payload)
            Jobs.start(nil)
        else
            ok, failure = false, handler_error
        end
    end
    if ok then
        if Jobs.complete(job) then
            io.stderr:write("Completed job ", tostring(job.id), " (", job.name, ")\n")
        else
            io.stderr:write("Job lease expired before completion ", tostring(job.id), " (", job.name, ")\n")
        end
    else
        local terminal = Jobs.fail(job, failure, options.backoff or 5)
        io.stderr:write(terminal and "Failed permanently" or "Job will retry", " ", tostring(job.id),
            " (", job.name, "): ", tostring(failure), "\n")
    end
    return true
end

function Worker.run(options)
    options = options or {}
    local queue = options.queue or "default"
    assert(type(queue) == "string" and queue:match("^[a-z][a-z0-9_.-]*$") and #queue <= 100,
        "expected a valid queue name")
    if options.once then Worker.once(options); return 0 end
    local socket = require("socket")
    io.stderr:write("Luxid worker listening on queue ", queue, "\n")
    while true do
        local worked = Worker.once(options)
        if not worked then socket.sleep(options.sleep or 1) end
    end
end

return Worker
