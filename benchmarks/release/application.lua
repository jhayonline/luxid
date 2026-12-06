local app = require("benchmarks.micro.application")
local routes = require("luxid.http.router").new()
routes:post("/", require("luxid.auth.auth").required, require("examples.issues.controller").create)
app:mount("/issues", routes)
return app
