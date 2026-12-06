local Project = {}
local application_path
local application
local framework_root = debug.getinfo(1, "S").source:match("^@(.*)/src/engine/core/project%.lua$") or "."

function Project.framework_root()
    return framework_root
end
