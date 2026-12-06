local App = require("engine.core.app")
local Router = require("engine.http.router")
local example = require("benchmarks.micro.application")

local issue = example:dispatch("GET", "/issues/1")
assert(issue.status == 200 and issue.body.id == 1 and issue.body.title == "First issue")
assert(example:dispatch("GET", "/missing").status == 404)
local rejected = example:dispatch("POST", "/issues/1")
assert(rejected.status == 405 and rejected.allow == "GET")

local routes = Router.new()
routes:get("/private", function(context)
    return context:json({ error = "Sign in" }, 401)
end, function()
    error("guard did not stop dispatch")
end)
routes:get("/shared/:id", function(context)
    local id = context.params.id
    assert(context.user == nil)
    context.user = coroutine.running()
    coroutine.yield()
    assert(context.params.id == id)
end, function(context)
    assert(context.user == coroutine.running())
    return context:json({ id = context.params.id })
end)
routes:get("/empty", function() end)

local app = App.new()
app:mount("/", routes)
assert(app:dispatch("GET", "/private").status == 401)
local client = require("engine.testing.test").client(app)
local logs = {}
local original_ngx = ngx
ngx = { ERR = 1, log = function(level, message)
    assert(level == 1)
    logs[#logs + 1] = message
end }
local empty = client:get("/empty")
assert(empty.status == 500 and empty.body.error == "Internal server error")
