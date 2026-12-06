#!/bin/sh
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf "$sandbox"' EXIT
cd "$sandbox"
"$root/bin/luxid" new completion >/dev/null
cd completion
"$root/bin/luxid" gen controller todos >/dev/null
test -f .luarc.json
rg -q -F -- '---@param context Luxid.Context' src/controllers/todos.lua
rg -q -F -- '---@param schema Luxid.Schema' src/migrations/*_create_todos.lua
cat > src/models/todos.lua <<'LUA'
local Model = require("engine.database.orm.model")

---@class TodoRecord: Luxid.Record
---@field title string

---@type Luxid.Model<TodoRecord>
local Todo = Model.define("Todo", { id = Model.field.integer(), title = Model.field.string() })
return Todo
LUA

cat > src/probes.lua <<'LUA'
local App = require("engine.core.app")
local app = App.new()
app:PROBE("mount", "routes", "policy", "dispatch")
local Router = require("engine.http.router")
local routes = Router.new()
routes:PROBE("get", "post", "patch", "delete")
local Todo = require("src.models.todos")
Todo:PROBE("where", "select", "order_by", "with", "paginate", "all", "count", "exists", "first", "limit", "create", "find", "with_locked", "factory", "belongs_to", "has_many")
Todo:where("id", 1):PROBE("where", "paginate", "first")
local todo = Todo:where("id", 1):first()
local record = todo.PROBE("id", "title", "update", "delete")
local created = Todo:create({ title = "Example" })
local createdFields = created.PROBE("title", "id")
local page = Todo:paginate()
local paged = page.data[1].PROBE("title", "id")
local seeded = Todo:factory():create({ title = "Example" })
local seededFields = seeded.PROBE("title", "id")
---@param context Luxid.Context
local function index(context)
    context:PROBE("authorize", "download", "json", "json_array", "json_page", "no_content", "upload", "validate")
    local data = context.PROBE("params", "query", "user", "models")
    local upload = context:upload("file")
    local metadata = upload.PROBE("filename", "content_type", "data", "size")
end
routes:get("/todos", function(context)
    return context:PROBE("json", "validate")
end)
local migration = {}
---@param schema Luxid.Schema
function migration.up(schema)
    schema:PROBE("create_table", "create_index", "add_column", "drop_column", "drop_table", "drop_index")
    schema:create_table("todos", function(columns)
        columns:PROBE("id", "string", "integer", "bigint", "boolean", "binary", "text")
        columns:string("title"):PROBE("nullable", "unique", "references", "default", "primary_key")
    end)
end
local Test = require("engine.testing.test")
local client = Test.client()
client:PROBE("get", "post", "patch", "delete", "bearer")
local response = client:get("/todos")
local result = response.PROBE("status", "body", "headers")
Test.with_fakes(function(fakes)
    local types = fakes.PROBE("mail", "jobs", "storage")
end)
local Storage = require("engine.storage.storage")
local disk = Storage.disk()
disk:PROBE("put", "get", "delete")
LUA

cat > "$sandbox/verify.lua" <<'LUA'
local ok, failure = pcall(function()
    local buffer = vim.api.nvim_get_current_buf()
    local root = vim.fn.getcwd()
    vim.lsp.start({
        name = "luxid-test-luals",
        cmd = { vim.env.LUALS_BIN or "lua-language-server" },
        root_dir = root,
    }, { bufnr = buffer })
    assert(vim.wait(15000, function()
        return #vim.lsp.get_clients({ bufnr = buffer, name = "luxid-test-luals" }) > 0
    end), "LuaLS did not initialize")
    local client = vim.lsp.get_clients({ bufnr = buffer, name = "luxid-test-luals" })[1]

    local function check()
        local missing = {}
        for index, line in ipairs(vim.api.nvim_buf_get_lines(buffer, 0, -1, false)) do
            local position, expected = line:match("()PROBE%((.*)%)")
            if position then
                local completion = client:request_sync("textDocument/completion", {
                    textDocument = { uri = vim.uri_from_bufnr(buffer) },
                    position = { line = index - 1, character = position - 1 },
                    context = { triggerKind = 2, triggerCharacter = line:sub(position - 1, position - 1) },
                }, 1500, buffer)
                local result = completion and completion.result
                local labels = {}
                if type(result) == "table" then
                    for _, item in ipairs(result.items or result) do
                        local name = item.label:match("^[%w_]+")
                        if name then labels[name] = true end
                    end
                end
                for name in expected:gmatch('"([^"]+)"') do
                    if not labels[name] then missing[#missing + 1] = index .. ": " .. name end
                end
            end
        end
        return missing
    end

    local missing
    assert(vim.wait(12000, function()
        missing = check()
        return #missing == 0
    end, 250), function() return "Missing LuaLS completion: " .. table.concat(missing, ", ") end)
    print("Luxid LuaLS completion checks passed")
end)
if not ok then
    io.stderr:write((type(failure) == "function" and failure() or tostring(failure)) .. "\n")
    vim.cmd("cquit")
end
vim.cmd("qa!")
LUA

nvim --headless -u NONE src/probes.lua "+luafile $sandbox/verify.lua"
