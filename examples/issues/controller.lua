local Router = require("engine.http.router")

local auth = require("engine.auth.auth")
local Issue = require("examples.issues.model")

local Issues = {}

local function summary(issue)
  return {
    id = issue.id,
    title = issue.title,
    status = issue.status
  }
end
