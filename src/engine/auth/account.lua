local Output = require("engine.cli.output")

local function run()
    require("engine.core.project").load()
    local auth = require("engine.auth.auth")
    local password = assert(io.read("*l"), "a new password is required on stdin")
    if arg[1] == "create" then
        local id = auth.provision(arg[3], arg[2], password)
        Output.line("Created user " .. id, "success")
    else
        auth.reset_password(arg[2], password)
        Output.line("Password reset", "success")
    end
end
local ok, err = pcall(run)
if not ok then
    Output.error(tostring(err), "luxid: ")
    os.exit(1)
end
