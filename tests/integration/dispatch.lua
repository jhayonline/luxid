local App = require("engine.core.app")
local Router = require("engine.http.router")
local example = require("benchmarks.micro.application")

local issue = example:dispatch("GET", "/issues/1")
assert(issue.status == 200 and issue.body.id == 1 and issue.body.title == "First issue")
assert(example:dispatch("GET", "/missing").status == 404)
local rejected = example:dispatch("POST", "/issues/1")
assert(rejected.status == 405 and rejected.allow == "GET")
