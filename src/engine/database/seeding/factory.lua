local Files = require("engine.storage.data_files")
local Factory = {}
Factory.__index = Factory
local directory = "src/factories"

function Factory.load(model, name)
    local definition = Files.load(directory, name, "factory")
    return setmetatable({ model = model, definition = definition, sequence = 0 }, Factory)
end
