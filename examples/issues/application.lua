local App = require("engine.core.app")
local Issues = require("examples.issues.controller")

local Tokens = require("examples.tokens.controller")

local app = App.new()
app.migrations_dir = "examples/issues/migrations"
app:policy(require("examples.issues.model"), require("examples.issues.policy"))
app:mount("/issues", Issues.route())
app:mount("/tokens", Tokens.route())
return app
