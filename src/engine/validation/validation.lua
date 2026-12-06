local NULL = require("engine.database.database").NULL
local Rejection = require("engine.http.rejection")
local reject = Rejection.raise
local Validation = { is_response = Rejection.is_response }
---@class Luxid.ValidationDefinition
---@field rules Luxid.ValidationRules
---@field options Luxid.ValidationOptions
local Definition = {}

local function supported(rule)
    return type(rule) == "table" and (rule.type == "string" or rule.type == "integer" or rule.type == "boolean")
end

---@param rules Luxid.ValidationRules
---@param options? Luxid.ValidationOptions
---@return Luxid.ValidationDefinition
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

local function length(text)
    local i, count = 1, 0
    while i <= #text do
        local lead = text:byte(i)
        local size, low, high = 1, 128, 191
        if lead == 0 then return nil
        elseif lead < 128 then size = 1
        elseif lead >= 194 and lead <= 223 then size = 2
        elseif lead >= 224 and lead <= 239 then
            size = 3
            if lead == 224 then low = 160 elseif lead == 237 then high = 159 end
        elseif lead >= 240 and lead <= 244 then
            size = 4
            if lead == 240 then low = 144 elseif lead == 244 then high = 143 end
        else
            return nil
        end
        for offset = 1, size - 1 do
            local byte = text:byte(i + offset)
            if not byte or byte < low or byte > high then return nil end
            low, high = 128, 191
        end
        count = count + 1
        i = i + size
    end
    return count
end

Validation.text_length = length

---@param context Luxid.Context
---@param rules Luxid.ValidationRules|Luxid.ValidationDefinition
---@param options? Luxid.ValidationOptions
---@return table<string, any>
function Validation.validate(context, rules, options)
    if getmetatable(rules) == Definition then
        options = options or rules.options
        rules = rules.rules
    end
    if not context.input then
        local request = context.request
        if not request or not request.read_json then reject(400, { error = "Expected a JSON object" }) end
        local input, status, message = request.read_json()
        if not input then reject(status, { error = message }) end
        context.input = input
    end

    local result, errors = {}, {}
    local partial = options and options.partial
    if partial then
        for field in pairs(context.input) do
            if not rules[field] then errors[field] = "Field cannot be edited" end
        end
    end
    for field, rule in pairs(rules) do
        assert(supported(rule), "unsupported validation type")
        local value = context.input[field]
        if value == nil then
            if rule.required and not partial then errors[field] = "Required" end
        elseif rule.nullable and (value == NULL or value == context.request.json_null) then
            result[field] = NULL
        elseif rule.type == "integer" then
            if not Validation.integer(value) then errors[field] = "Expected a 32-bit integer"
            elseif rule.min and value < rule.min then errors[field] = "Too small"
            elseif rule.max and value > rule.max then errors[field] = "Too large"
            else result[field] = value end
        elseif rule.type == "boolean" then
            if type(value) == "boolean" then result[field] = value else errors[field] = "Expected a boolean" end
        elseif type(value) ~= "string" then
            errors[field] = "Expected a string"
        else
            local size = length(value)
            if not size then errors[field] = "Expected valid UTF-8 text without NUL"
            elseif rule.required and not value:find("%S") then errors[field] = "Required"
            elseif rule.max and size > rule.max then errors[field] = "Too long"
            else result[field] = value end
        end
    end
    if next(errors) then reject(422, { error = "Validation failed", errors = errors }) end
    return result
end

return Validation
