local Database = require("engine.database.database")

local Query = require("engine.database.query")
local Relations = require("engine.database.orm.relations")

local Model = { field = {}, NULL = Database.NULL }
local Field = {}
Field.__index = Field

function Field:nullable()
    self.optional = true
    return self
end

function Model.field.integer()
    return setmetatable({ kind = "integer" }, Field)
end

function Model.field.string()
    return setmetatable({ kind = "string" }, Field)
end

function Model.field.boolean()
    return setmetatable({ kind = "boolean" }, Field)
end

local integer = require("engine.validation.validation").integer

---@return Luxid.Model<Luxid.Record>
function Model.define(name, fields)
    assert(name:match("^[A-Z][A-Za-z0-9]*$"), "expected a model name such as Issue")
    local singular = name:gsub("(%l)(%u)", "%1_%2"):lower()
    local plural = singular .. "s"
    local table_name = Database.identifier(plural)
    local columns = {}
    for key, field in pairs(fields) do
        assert(getmetatable(field) == Field, "invalid model field: " .. key)
        columns[#columns + 1] = Database.identifier(key)
    end
    assert(fields.id and fields.id.kind == "integer" and not fields.id.optional, "expected an integer id")
    table.sort(columns)
    local projection = table.concat(columns, ", ")
    local model = {}
    local factory
    local relations = Relations.new()
    local record = { model = model, __index = function(instance, key)
        local method = model[key]
        if method ~= nil then return method end
        return relations:read(instance, key)
    end }
    function record.hydrate(row)
        if Database.mysql then
            for key, field in pairs(fields) do
                if field.kind == "integer" and row[key] ~= nil then
                    row[key] = assert(tonumber(row[key]), "invalid integer column: " .. key)
                elseif field.kind == "boolean" and row[key] ~= nil then
                    row[key] = row[key] == true or row[key] == 1 or row[key] == "1"
                end
            end
        end
        return setmetatable(row, record)
    end

    local root = Query.new(table_name, projection, fields, record, relations)
    local lookup = root.select_sql .. " WHERE " .. Database.identifier("id") .. " = $1"

    function model:select(...)
        return root:select(...)
    end

    function model:where(name, ...)
        return root:where(name, ...)
    end

    function model:order_by(name, direction)
        return root:order_by(name, direction)
    end

    function model:limit(maximum)
        return root:limit(maximum)
    end

    function model:with(name)
        return root:with(name)
    end

    function model:paginate(options)
        return root:paginate(options)
    end

    function model:all()
        return root:all()
    end

    function model:first()
        return root:first()
    end

    function model:exists()
        return root:exists()
    end

    function model:count()
        return root:count()
    end

    local function assignments(values, creating)
        local keys = {}
        for key, value in pairs(values) do
            local field = fields[key]
            assert(field and key ~= "id", "unknown or read-only field: " .. tostring(key))
            if value == Model.NULL then
                assert(field.optional, "required field: " .. key)
            elseif field.kind == "integer" then
                assert(integer(value), "expected integer: " .. key)
            elseif field.kind == "boolean" then
                assert(type(value) == "boolean", "expected boolean: " .. key)
            else
                assert(type(value) == "string", "expected string: " .. key)
            end
            keys[#keys + 1] = key
        end
        table.sort(keys)
        local names, placeholders, parameters = {}, {}, {}
        for i, key in ipairs(keys) do
            local placeholder = "$" .. i
            names[i] = Database.identifier(key)
            if not creating then names[i] = names[i] .. " = " .. placeholder end
            placeholders[i] = placeholder
            parameters[i] = values[key]
        end
        return names, placeholders, parameters
    end

    local function find(id, sql)
        if type(id) == "string" and id:match("^%-?%d+$") then id = tonumber(id) end
        if not integer(id) then return nil end
        local row = Database.query(sql, id)[1]
        if row then return record.hydrate(row) end
    end

    function model:find(id)
        return find(id, lookup)
    end

    function model:factory()
        if not factory then factory = require("engine.database.seeding.factory").load(model, plural) end
        return factory
    end

    function model:with_locked(id, work)
        return Database.transaction(function()
            return work(find(id, Database.sqlite and lookup or lookup .. " FOR UPDATE"))
        end)
    end

    function model:create(values)
        local names, placeholders, parameters = assignments(values, true)
        local insert = Database.mysql and "() VALUES ()" or "DEFAULT VALUES"
        if #names > 0 then
            insert = "(" .. table.concat(names, ", ") .. ") VALUES (" .. table.concat(placeholders, ", ") .. ")"
        end
        if Database.mysql then
            local sql = "INSERT INTO " .. table_name .. " " .. insert
            local result = Database.query(sql, unpack(parameters))
            local id = assert(tonumber(result.insert_id), "MySQL did not return an inserted ID")
            return record.hydrate(assert(Database.query(lookup, id)[1], "created record could not be loaded"))
        end
        local sql = "INSERT INTO " .. table_name .. " " .. insert .. " RETURNING " .. projection
        return record.hydrate(Database.query(sql, unpack(parameters))[1])
    end

    function model:update(values)
        assert(getmetatable(self) == record and self.id, "update requires a loaded record")
        local names, _, parameters = assignments(values, false)
        if #names == 0 then return self end
        parameters[#parameters + 1] = self.id
        local sql = "UPDATE " .. table_name .. " SET " .. table.concat(names, ", ")
            .. " WHERE " .. Database.identifier("id") .. " = $" .. #parameters
        if not Database.mysql then sql = sql .. " RETURNING " .. projection end
        local row
        if Database.mysql then
            Database.query(sql, unpack(parameters))
            row = Database.query(lookup, self.id)[1]
        else
            row = Database.query(sql, unpack(parameters))[1]
        end
        row = record.hydrate(assert(row, "record no longer exists"))
        for key in pairs(fields) do self[key] = row[key] end
        return self
    end

    function model:delete()
        assert(getmetatable(self) == record and self.id, "delete requires a loaded record with an id")
        local rows
        if Database.mysql then
            rows = Database.query("DELETE FROM " .. table_name .. " WHERE " .. Database.identifier("id") .. " = $1", self.id)
        else
            local id = Database.identifier("id")
            rows = Database.query("DELETE FROM " .. table_name .. " WHERE " .. id .. " = $1 RETURNING " .. id, self.id)
        end
        self.id = nil
        return Database.mysql and rows.affected_rows > 0 or rows[1] ~= nil
    end

    relations:register(name, model, root, singular .. "_id")
    return model
end

return Model
