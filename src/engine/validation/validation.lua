local NULL = require("engine.database.database").NULL
local Rejection = require("engine.http.rejection")
local reject = Rejection.raise
local Validation = { is_response = Rejection.is_response }
local Definition = {}

local function supported(rule)
    return type(rule) == "table" and (rule.type == "string" or rule.type == "integer" or rule.type == "boolean")
end

function Validation.define(rules, options)
    assert(type(rules) == "table", "expected a table of validation rules")
    assert(options == nil or type(options) == "table", "expected validation options as a table")
    local partial = options and options.partial
    assert(partial == nil or type(partial) == "boolean", "validation partial must be a boolean")
    local compiled = {}
    for field, rule in pairs(rules) do
        assert(type(field) == "string" and field ~= "", "expected a validation field name")
        assert(supported(rule), "unsupported validation type for " .. field)
        local copy = {}
        for key, value in pairs(rule) do copy[key] = value end
        compiled[field] = copy
    end
    return setmetatable({ rules = compiled, options = { partial = partial } }, Definition)
end

function Validation.generate(name)
    return require("engine.storage.data_files").generate("src/requests", name,
        'local Validation = require("engine.validation.validation")\n\nreturn Validation.define({})\n')
end

function Validation.integer(value)
    return type(value) == "number" and value >= -2147483648 and value <= 2147483647
        and value == math.floor(value)
end
