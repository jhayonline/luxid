local Database = require("engine.database.database")

local Rejection = require("engine.http.rejection")

local Query = {}
Query.__index = Query

local operators = { ["="] = true, ["<>"] = true, ["!="] = true, ["<"] = true,
    ["<="] = true, [">"] = true, [">="] = true }

function Query.new(table_name, projection, fields, record, relations)
    return setmetatable({
        table_name = table_name,
        select_sql = "SELECT " .. projection .. " FROM " .. table_name,
        fields = fields,
        record = record,
        relations = relations,
    }, Query)
end

local function refine(query)
    return setmetatable({
        table_name = query.table_name,
        select_sql = query.select_sql,
        fields = query.fields,
        record = query.record,
        relations = query.relations,
        includes = query.includes,
        selected = query.selected,
        filters = query.filters,
        ordering = query.ordering,
        maximum = query.maximum,
    }, Query)
end

local function column(query, name)
    assert(query.fields[name], "unknown query column: " .. tostring(name))
    return Database.identifier(name)
end

function Query:select(...)
    local names, selected = {}, {}
    assert(select("#", ...) > 0, "select requires at least one field")
    for i = 1, select("#", ...) do
        local name = select(i, ...)
        names[i] = column(self, name)
        assert(not selected[name], "duplicate selected field: " .. name)
        selected[name] = true
    end
    for _, relation in ipairs(self.includes or {}) do
        assert(selected[self.relations.parents[relation].key], "select the foreign key for " .. relation)
    end
    local query = refine(self)
    query.selected = selected
    query.select_sql = "SELECT " .. table.concat(names, ", ") .. " FROM " .. self.table_name
    return query
end

function Query:where(name, ...)
    local count = select("#", ...)
    assert(count == 1 or count == 2, "expected a value or an operator and value")
    local operator, value = "=", ...
    if count == 2 then operator, value = ... end
    assert(operators[operator], "unsupported query operator")
    assert(value ~= nil, "use Model.NULL to filter for null")
    local sql = column(self, name) .. " " .. operator
    if value == Database.NULL then
        assert(operator == "=" or operator == "<>" or operator == "!=", "invalid null comparison")
        sql = column(self, name) .. (operator == "=" and " IS NULL" or " IS NOT NULL")
        value = nil
    else
        assert(type(value) == "string" or type(value) == "number" or type(value) == "boolean", "expected a scalar filter value")
    end
    local query = refine(self)
    query.filters = { unpack(self.filters or {}) }
    query.filters[#query.filters + 1] = { sql = sql, value = value }
    return query
end

function Query:order_by(name, direction)
    direction = direction or "asc"
    assert(direction == "asc" or direction == "desc", "expected asc or desc")
    local order = column(self, name) .. " " .. direction:upper()
    local query = refine(self)
    query.ordering = self.ordering and self.ordering .. ", " .. order or order
    return query
end

function Query:limit(maximum)
    assert(type(maximum) == "number" and maximum >= 0 and maximum <= 2147483647
        and maximum == math.floor(maximum), "expected a nonnegative integer limit")
    local query = refine(self)
    query.maximum = maximum
    return query
end

function Query:with(name)
    assert(self.relations.parents[name], "expected a belongs_to relationship: " .. tostring(name))
    local query = refine(self)
    assert(not self.selected or self.selected[self.relations.parents[name].key], "select the foreign key for " .. name)
    query.includes = { unpack(self.includes or {}) }
    for _, existing in ipairs(query.includes) do
        if existing == name then return query end
    end
    query.includes[#query.includes + 1] = name
    return query
end

local function compile(self, sql, ordering, maximum)
    local parameters = {}
    if self.filters then
        local conditions = {}
        for index, filter in ipairs(self.filters) do
            local condition = filter.sql
            if filter.value ~= nil then
                parameters[#parameters + 1] = filter.value
                condition = condition .. " $" .. #parameters
            end
            conditions[index] = condition
        end
        sql = sql .. " WHERE " .. table.concat(conditions, " AND ")
    end
    if ordering then sql = sql .. " ORDER BY " .. ordering end
    if maximum then
        parameters[#parameters + 1] = maximum
        sql = sql .. " LIMIT $" .. #parameters
    end
    return sql, parameters
end

local function fetch(self)
    local sql, parameters = compile(self, self.select_sql, self.ordering, self.maximum)
    return Database.query(sql, unpack(parameters))
end

local function hydrate(self, rows)
    local records = {}
    for index, row in ipairs(rows) do
        records[index] = self.record.hydrate(row)
    end
    if self.includes then
        for _, name in ipairs(self.includes) do self.relations:load(name, records) end
    end
    return records
end

function Query:all()
    return hydrate(self, fetch(self))
end

function Query:first()
    return self:limit(math.min(self.maximum or 1, 1)):all()[1]
end

function Query:exists()
    local maximum = math.min(self.maximum or 1, 1)
    local sql, parameters = compile(self, "SELECT 1 FROM " .. self.table_name, nil, maximum)
    return Database.query(sql, unpack(parameters))[1] ~= nil
end

function Query:count()
    local select_sql = self.maximum and "SELECT 1 FROM " or "SELECT COUNT(*) AS total FROM "
    local sql, parameters = compile(self, select_sql .. self.table_name, nil, self.maximum)
    if self.maximum then sql = "SELECT COUNT(*) AS total FROM (" .. sql .. ") AS matched" end
    return tonumber(Database.query(sql, unpack(parameters))[1].total)
end

local function encode_cursor(id)
    return string.format("v1_%08x", id + 2147483648)
end

local function decode_cursor(cursor)
    if type(cursor) ~= "string" or #cursor ~= 11 or not cursor:match("^v1_[0-9a-f]+$") then
        Rejection.raise(400, { error = "Invalid pagination cursor" })
    end
    return tonumber(cursor:sub(4), 16) - 2147483648
end

function Query:paginate(options)
    options = options or {}
    assert(not self.selected or self.selected.id, "select id to paginate")
    local size = options.per_page
    if size == nil then size = 20 end
    assert(type(size) == "number" and size >= 1 and size < 2147483647 and size == math.floor(size),
        "per_page must be a positive integer below 2147483647")
    assert(not self.ordering and not self.maximum, "paginate supplies its own ordering and limit")

    local query = self
    if options.after ~= nil then
        query = query:where("id", "<", decode_cursor(options.after))
    end
    query = query:order_by("id", "desc"):limit(size + 1)
    local rows = fetch(query)
    if Database.mysql then
        for _, row in ipairs(rows) do row.id = assert(tonumber(row.id), "invalid integer column: id") end
    end
    local cursor
    if #rows > size then
        rows[size + 1] = nil
        cursor = encode_cursor(rows[size].id)
    end
    return { data = hydrate(query, rows), next_cursor = cursor }
end

return Query
