local Test = { NULL = require("engine.database.database").NULL }
local Client = {}
Client.__index = Client

function Test.client(app, client_ip)
    if app == nil then app = require("engine.core.project").load() end
    return setmetatable({ app = app, client_ip = client_ip }, Client)
end

function Test.with_fakes(options, work)
    return require("engine.testing.test_fakes").run(options, work)
end
