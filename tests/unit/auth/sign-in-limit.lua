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

local function sign_in(client, password)
    return client:post("/tokens", { email = "user@example.test", password = password })
end

for i = 1, 10 do assert(sign_in(first, "wrong").status == 401) end
now = now + 12
local limited = sign_in(first, "correct")
assert(limited.status == 429 and limited.retry_after == 48 and checks == 10)
assert(sign_in(second, "correct").status == 201 and checks == 11)
now = now + 47
assert(first:post("/tokens", {}).retry_after == 1)
now = now + 1
assert(sign_in(first, "correct").status == 201 and checks == 12)
print("Sign-in rate limit checks passed")
