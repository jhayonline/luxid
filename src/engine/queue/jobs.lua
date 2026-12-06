local Database = require("engine.database.database")
local Jobs = { handlers = {} }
local active_job

local function file_for(name)
    if type(name) == "string" and #name <= 100 and name:match("^[a-z][a-z0-9_]*$") then
        return "src/jobs/" .. name .. ".lua"
    end
end

function Jobs.generate(name)
    local path = assert(file_for(name), "expected a job name such as send_receipt (lowercase letters, digits, and underscores)")
    local project = require("engine.core.project")
    local application = project.application_path()
    local app = assert(io.open(application, "r"), "run luxid gen job from the application root")
    app:close()
end
