local function run()
    require("engine.core.project").load()
    local auth = require("engine.auth.auth")
    local password = assert(io.read("*l"), "a new password is required on stdin")
    if arg[1] == "create" then
        local id = auth.provision(arg[3], arg[2], password)
        print("Created user " .. id)
    else
        auth.reset_password(arg[2], password)
        print("Password reset")
    end
end
local ok, err = pcall(run)
if not ok then
    io.stderr:write("luxid: ", tostring(err), "\n")
    os.exit(1)
end
