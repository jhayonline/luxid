local App = require("engine.core.app")
local Test = require("engine.testing.test")
local auth = require("engine.auth.auth")
local app = App.new()
app:mount("/tokens", require("examples.tokens.controller").route())

local first = Test.client(app, "192.0.2.1")
local second = Test.client(app, "192.0.2.2")
local now, checks = 100, 0
os.time = function() return now end
auth.sign_in = function(_, password)
    checks = checks + 1
    if password == "correct" then return "issued" end
end
