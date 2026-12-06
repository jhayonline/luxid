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

local function storage()
    local roots = {}
    return {
        disk = function(_, disk)
            disk = disk or require("engine.storage.storage").disk()
            assert(type(disk) == "table" and type(disk.root) == "string", "expected a local storage disk")
            local fake = roots[disk.root]
            if fake then return fake end
            local objects = {}
            fake = {
                put = function(_, key, bytes)
                    objects[key] = bytes
                    return true
                end,
                get = function(_, key)
                    local bytes = objects[key]
                    if bytes == nil then return nil, "not found" end
                    return bytes
                end,
                delete = function(_, key)
                    if objects[key] == nil then return false end
                    objects[key] = nil
                    return true
                end,
            }
            roots[disk.root] = fake
            return fake
        end,
    }
end

local builders = { mail = mail, jobs = jobs, storage = storage }

function Fakes.run(options, work)
    if type(options) == "function" and work == nil then
        work, options = options, { mail = true, jobs = true, storage = true }
    end
    assert(type(options) == "table" and type(work) == "function", "expected test fake options and a callback")
    local fakes = {}
    for name, enabled in pairs(options) do
        local build = builders[name]
        assert(build and enabled == true, "expected mail, jobs, or storage set to true")
        fakes[name] = build()
    end
    return Scope.run(fakes, work)
end

return Fakes
