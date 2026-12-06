# Editor completion with LuaLS

Open the Luxid app root in an editor with LuaLS. New apps include a `.luarc.json` that selects LuaJIT and loads the engine from `.luxid/current/src/`. This keeps completion in sync with the framework version the app runs.

After upgrading an older app, restart LuaLS. If the project has no LuaLS configuration and the editor cannot resolve `engine.*`, copy `resources/templates/luarc.json` from the Luxid checkout to the app root as `.luarc.json`. Merge the relevant settings when an app already has its own configuration.

## Controllers and migrations

New controllers and migrations include type annotations for their parameters. For functions in an existing app, add the annotation above the function to enable completion inside it:

```lua
---@param context Luxid.Context
function Todos.index(context)
    local records = Todo:order_by("id"):all()
    return context:json_array(records)
end
```

Use `---@param schema Luxid.Schema` on a migration's `up` and `down` functions. LuaLS infers the column-builder type in callbacks passed to `schema:create_table()` and `schema:add_column()`.

## Model-specific fields

Luxid provides the shared model, query, record, factory, and pagination types. Declare your app's additional fields when you want LuaLS to suggest them on returned records:

```lua
local Model = require("engine.database.orm.model")
local field = Model.field

---@class TodoRecord: Luxid.Record
---@field title string
---@field completed boolean

---@type Luxid.Model<TodoRecord>
local Todo = Model.define("Todo", {
    id = field.integer(),
    title = field.string(),
    completed = field.boolean(),
})

return Todo
```

A field declaration describes the Lua value you expect to receive. Use an optional field for nullable columns and for fields that may be omitted by a projection. SQL query results, arbitrary JSON payloads, and model-specific relationship names need types from your app.
