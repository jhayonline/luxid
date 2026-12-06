local app = require("benchmarks.micro.application")
local routes = require("engine.http.router").new()
routes:post("/", require("engine.auth.auth").required, require("examples.issues.controller").create)
app:mount("/issues", routes)
return app
