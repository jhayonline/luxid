local App = require("luxid.core.app")
local Issues = require("benchmarks.micro.controller")

local app = App.new()
app:mount("/issues", Issues.route())
return app
