local Output = require("engine.cli.output")
local Repl = {}

local function pack(...)
    return { n = select("#", ...), ... }
end

local function inspect(value, depth, seen)
    local kind = type(value)
    if kind == "string" then return string.format("%q", value) end
    if kind ~= "table" then return tostring(value) end
    if seen[value] then return "<cycle>" end
    if depth >= 4 then return "{...}" end

    seen[value] = true
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(left, right)
        if type(left) == type(right) then return tostring(left) < tostring(right) end
        return type(left) < type(right)
    end)

    local entries = {}
    for index = 1, math.min(#keys, 50) do
        local key = keys[index]
        local label = type(key) == "string" and key:match("^[%a_][%w_]*$") and key
            or "[" .. inspect(key, depth + 1, seen) .. "]"
        entries[#entries + 1] = string.rep("  ", depth + 1) .. label .. " = " .. inspect(value[key], depth + 1, seen)
    end
    if #keys > 50 then entries[#entries + 1] = string.rep("  ", depth + 1) .. "..." end
    seen[value] = nil
    if #entries == 0 then return "{}" end
    return "{\n" .. table.concat(entries, ",\n") .. "\n" .. string.rep("  ", depth) .. "}"
end

local function load_models()
    local models = {}
    local modern = require("engine.core.project").application_path() == "src/application.lua"
    local command = modern and "find src/models -type f -name '*.lua' -print 2>/dev/null; find examples -type f -name model.lua -print 2>/dev/null"
        or "find features examples -type f -name model.lua -print 2>/dev/null"
    local pipe = io.popen(command, "r")
    if not pipe then return models end
    for path in pipe:lines() do
        local module = path:gsub("^%./", ""):gsub("%.lua$", ""):gsub("/", ".")
        local name = modern and module:match("^src%.models%.([^.]+)$") or module:match("%.([^.]+)%.model$")
        if name and not models[name] then
            local ok, model = pcall(require, module)
            if ok then
                models[name] = model
                Output.line("Loaded model: " .. Output.style("models." .. name, "command"))
            else
                Output.error(tostring(model):match("^[^\n]+"), "Could not load " .. module .. ": ")
            end
        end
    end
    pipe:close()
    return models
end

local function help()
    Output.usage([[Luxid REPL

Available values:
  app       the loaded application
  db        the configured database module
  models    discovered models, keyed by filename in src/models

Examples:
  models.issues:count()
  models.issues:order_by("id", "desc"):limit(10):all()
  db.query("SELECT name FROM users ORDER BY id")
  help
  exit

Enter one Lua statement or expression per line. Global assignments persist between lines; local variables do not. Database writes are allowed.
]])
end

function Repl.run()
    local app = require("engine.core.project").load()
    local values = {
        app = app,
        db = require("engine.database.database"),
        models = load_models(),
    }
    values._G = values
    setmetatable(values, { __index = _G })

    Output.line("Luxid REPL (" .. tostring(values.db.driver) .. "). Type help for examples; Ctrl-D or exit to leave.", "heading")
    while true do
        io.write(Output.style("luxid> ", "command"))
        io.flush()
        local source = io.read("*l")
        if source == nil or source == "exit" or source == "quit" then
            io.write("Goodbye.\n")
            return 0
        elseif source == "help" then
            help()
        elseif source:match("%S") then
            local chunk, compile_error = loadstring("return " .. source, "luxid repl")
            if not chunk then chunk, compile_error = loadstring(source, "luxid repl") end
            if not chunk then
                Output.error(tostring(compile_error), "Syntax error: ")
            else
                setfenv(chunk, values)
                local result = pack(pcall(chunk))
                if not result[1] then
                    Output.error(tostring(result[2]))
                else
                    for index = 2, result.n do
                        io.write(inspect(result[index], 0, {}), "\n")
                    end
                end
            end
        end
    end
end

return Repl
