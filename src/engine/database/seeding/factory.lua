local Files = require("engine.storage.data_files")
local Factory = {}
Factory.__index = Factory
local directory = "src/factories"

function Factory.load(model, name)
    local definition = Files.load(directory, name, "factory")
    return setmetatable({ model = model, definition = definition, sequence = 0 }, Factory)
end

function Factory:make(overrides)
    if overrides == nil then overrides = {} end
    assert(type(overrides) == "table", "factory overrides must be a table")
    self.sequence = self.sequence + 1
    local defaults = self.definition(self.sequence)
    assert(type(defaults) == "table", "factory definition must return a table of attributes")
    local attributes = {}
    for key, value in pairs(defaults) do attributes[key] = value end
    for key, value in pairs(overrides) do attributes[key] = value end
    return attributes
end

function Factory:create(overrides)
    return self.model:create(self:make(overrides))
end

function Factory.generate(name)
    assert(type(name) == "string" and name:match("^[a-z][a-z0-9_]*s$"),
        "expected a plural model table name such as todos")
    return Files.generate(directory, name, "return function(sequence)\n    return {}\nend\n")
end

return Factory
