# Models, migrations, and seed data

Define Active Record fields with `engine.database.orm.model` in `src/models/`. The model declaration describes the Lua record. A migration under `src/migrations/` creates or changes the SQL table.

```lua
local Model = require("engine.database.orm.model")
local field = Model.field

return Model.define("Todo", {
    id = field.integer(),
    title = field.string(),
    completed = field.boolean(),
})
```

Use `Todo:find(id)` to find a record, `Todo:create(attributes)` to insert one, and `todo:update(attributes)` to update it. Use `luxid gen migration add_completed_to_todos` for a new schema change and implement its `up(schema)` and `down(schema)` functions. Run `luxid migrate` to apply it explicitly.

Use `luxid gen factory todos` for model defaults in tests. Use `luxid gen seeder database` and `luxid seed` for data you intentionally want to load into the configured database.
