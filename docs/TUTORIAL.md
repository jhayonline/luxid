# Build a Todo API with Luxid

This tutorial builds a small JSON API one piece at a time. You will create an app, add authentication, store todos in a database, protect each user's records, and exercise the API with HTTP requests.

The tutorial uses SQLite so you can start without configuring a database server. Luxid also supports PostgreSQL and MySQL; models and schema-builder migrations can work with any of the three databases.

## What you will build

| Method | Path | Purpose |
| --- | --- | --- |
| `POST` | `/tokens` | Sign in and receive a bearer token |
| `GET` | `/todos` | List your todos |
| `POST` | `/todos` | Create a todo |
| `GET` | `/todos/:id` | Read one todo |
| `PATCH` | `/todos/:id` | Change its title or completion state |
| `DELETE` | `/todos/:id` | Delete it |

Every todo belongs to the signed-in user. A user's token cannot read, change, or delete another user's todo.

## 1. Create the application

Run `luxid new` from the directory where you keep projects. Replace `/path/to/luxid` with the path to your Luxid checkout.

```sh
/path/to/luxid/bin/luxid new todo-api
cd todo-api
```

The generated app starts in `src/application.lua` and uses SQLite by default. The `luxid` command on your PATH runs the framework version bundled in the app’s hidden `.luxid/` directory.

**Check your understanding:** Which file will hold the database? Do you need to start PostgreSQL before running the app?

<details>
<summary>Answer</summary>

The database file is `storage/development.sqlite3`. Luxid creates it when the first database operation runs. You do not need PostgreSQL for this tutorial.

</details>

## 2. Generate authentication and the Todo feature

Use `luxid gen` to add authentication and scaffold the Todo controller:

```sh
luxid gen auth
luxid gen controller todos
```

Each command adds its mount to `src/application.lua`. Open that file to see how the generated routes are assembled:

```lua
local App = require("engine.core.app")

local app = App.new({
    database = {
        driver = "sqlite",
        path = "storage/development.sqlite3",
    },
})
app.migrations_dir = "src/migrations"
app:mount("/", require("src.controllers.auth").route())
app:mount("/todos", require("src.controllers.todos").route())

return app
```

The auth router provides `POST /tokens`. The generated todo controller currently provides a simple list endpoint. We will replace it with an authenticated CRUD API.

**Try it:** Run `luxid routes`. Find the route that will receive `GET /todos` and the route that will receive `POST /tokens`.

## 3. Give todos the fields they need

The controller generator created a `Todo` model and a migration containing only an ID. Open `src/models/todos.lua` and define the fields:

```lua
local Model = require("engine.database.orm.model")
local field = Model.field

local Todo = Model.define("Todo", {
    id = field.integer(),
    user_id = field.integer(),
    title = field.string(),
    completed = field.boolean(),
})

return Todo
```

Model names determine table names: `Todo` maps to `todos`. The fields describe which values a loaded record contains and which values Luxid permits writes to.

Now open the generated `src/migrations/*_create_todos.lua` file. Replace the `migration.up` function with:

```lua
function migration.up(schema)
    schema:create_table("todos", function(columns)
        columns:id()
        columns:integer("user_id"):references("users", "id", { on_delete = "cascade" })
        columns:string("title", 200)
        columns:boolean("completed"):default(false)
    end)
    schema:create_index("todos", { "user_id", "id" }, { name = "todos_user_id_id_idx" })
end
```

Replace `migration.down` with:

```lua
function migration.down(schema)
    schema:drop_index("todos_user_id_id_idx")
    schema:drop_table("todos")
end
```

The foreign key makes the owner mandatory. Deleting a user cascades to their todos. The index supports listing one user's todos in ID order.

**Pause and predict:** What should the database do if a request tries to create a todo with no `user_id`?

<details>
<summary>Answer</summary>

The `user_id` column is non-null by default. The database rejects the insert. In our controller, the user ID comes from the authenticated request context, never from client input.

</details>

## 4. Add a policy for ownership

Create `src/policies/todos.lua`:

```lua
local function is_owner(user, todo)
    return user.id == todo.user_id
end

return {
    view = is_owner,
    edit = is_owner,
    delete = is_owner,
}
```

Luxid pairs this policy with `src/models/todos.lua` when the app loads because both files are named `todos.lua`.

The authorization rule is intentionally small: a user may act on a todo only when its `user_id` matches their ID. Controllers call `context:authorize`; Luxid returns `403 Forbidden` when the policy denies the action.

## 5. List and create todos

Run `luxid gen request create_todo` and replace `src/requests/create_todo.lua` with:

```lua
local Validation = require("engine.validation.validation")

return Validation.define({
    title = { type = "string", required = true, max = 200 },
})
```

Replace `src/controllers/todos.lua` with the following first two actions:

```lua
local Router = require("engine.http.router")
local auth = require("engine.auth.auth")
local Todo = require("src.models.todos")
local CreateTodo = require("src.requests.create_todo")

local Todos = {}

local function present(todo)
    return {
        id = todo.id,
        title = todo.title,
        completed = todo.completed,
    }
end

function Todos.index(context)
    local todos = Todo:where("user_id", context.user.id)
        :order_by("id", "desc")
        :limit(50)
        :all()
    local items = {}
    for index, todo in ipairs(todos) do
        items[index] = present(todo)
    end
    return context:json_array(items)
end

function Todos.create(context)
    local input = context:validate(CreateTodo)
    local todo = Todo:create({
        user_id = context.user.id,
        title = input.title,
        completed = false,
    })
    return context:json(present(todo), 201)
end
```

The controller gets the owner from `context.user`. The request body cannot choose its own `user_id`. `context:validate` reads and validates JSON only after the auth middleware allows the request.

**Exercise:** Add the `route()` function at the bottom of the file. It should create a router and register `GET /` and `POST /`, with `auth.required` before each action. Check your answer below.

<details>
<summary>Route answer</summary>

```lua
function Todos.route()
    local routes = Router.new()
    routes:get("/", auth.required, Todos.index)
    routes:post("/", auth.required, Todos.create)
    return routes
end

return Todos
```

</details>

## 6. Read, edit, and delete one todo

Add a helper that finds a record and checks its policy. The record lookup happens first so a missing ID returns `404`; a record owned by someone else returns `403`.

```lua
local function find_authorized(context, action)
    local todo = Todo:find(context.params.id)
    if not todo then
        return nil, context:json({ error = "Todo not found" }, 404)
    end
    context:authorize(action, todo)
    return todo
end
```

Add the detail action:

```lua
function Todos.show(context)
    local todo, response = find_authorized(context, "view")
    if response then return response end
    return context:json(present(todo))
end
```

Run `luxid gen request edit_todo` and replace `src/requests/edit_todo.lua` with this definition. Fields omitted from a PATCH remain unchanged.

```lua
local Validation = require("engine.validation.validation")

return Validation.define({
    title = { type = "string", max = 200 },
    completed = { type = "boolean" },
}, { partial = true })
```

Then add the action to the controller:

```lua
local EditTodo = require("src.requests.edit_todo")

function Todos.edit(context)
    local todo, response = find_authorized(context, "edit")
    if response then return response end
    local changes = context:validate(EditTodo)
    todo:update(changes)
    return context:json(present(todo))
end
```

Add delete:

```lua
function Todos.remove(context)
    local todo, response = find_authorized(context, "delete")
    if response then return response end
    todo:delete()
    return context:no_content()
end
```

Register the routes in `Todos.route()`:

```lua
routes:get("/:id", auth.required, Todos.show)
routes:patch("/:id", auth.required, Todos.edit)
routes:delete("/:id", auth.required, Todos.remove)
```

**Checkpoint:** What response do you expect for (1) an anonymous request, (2) an invalid `completed` value, (3) a missing ID, and (4) another user's todo?

<details>
<summary>Expected responses</summary>

1. `401 Unauthorized`
2. `422 Unprocessable Entity`
3. `404 Not Found`
4. `403 Forbidden`

</details>

## 7. Add a request test

Replace `src/tests/todos.lua`. `Test.client()` loads the current app for you. Requests go through the real routes, middleware, validation, models, and policies in the same process.

```lua
local Test = require("engine.testing.test")
local auth = require("engine.auth.auth")
local client = Test.client()

local first_id = auth.provision("Todo Owner", "todo-owner@example.test", "tutorial password")
local other_id = auth.provision("Other User", "other-user@example.test", "tutorial password")
local owner = client:bearer(auth.issue(first_id))
local other = client:bearer(auth.issue(other_id))

assert(client:get("/todos").status == 401)
assert(owner:post("/todos", {}).status == 422)

local created = owner:post("/todos", { title = "Learn Luxid" })
assert(created.status == 201 and created.body.completed == false)
local path = "/todos/" .. created.body.id

assert(owner:get(path).status == 200)
assert(other:get(path).status == 403)
assert(other:patch(path, { completed = true }).status == 403)

local updated = owner:patch(path, { completed = true })
assert(updated.status == 200 and updated.body.completed == true)
assert(other:delete(path).status == 403)
assert(owner:delete(path).status == 204)
assert(owner:get(path).status == 404)
```

**Make it yours:** Add a test that tries to set `user_id` in a PATCH body. It should receive 422 because `user_id` is absent from the edit request definition.

Run the app's request tests:

```sh
luxid test
```

The test runner reads the app's SQLite configuration and uses a separate temporary database file. Your development database remains unchanged.

**Try it:** Run `luxid gen factory todos` and have the function in `src/factories/todos.lua` return `{ title = "Test todo " .. sequence, completed = false }`. In a request test, use `Todo:factory():create({ user_id = first_id })` when you need a Todo already in the database. For demo data you can load into a development database on demand, see [Factories and seeders](../README.md#factories-and-seeders).

## 8. Migrate and start the API

Apply the app's migrations, then run the server:

```sh
luxid migrate
luxid dev
```

Keep the server running. In a second terminal, move to the application directory before running the account command:

```sh
cd /path/to/todo-api
```

Create a user. Luxid prompts for a password without echoing it:

```sh
luxid user create learner@example.test "Todo Learner"
```

Sign in:

```sh
curl -i http://127.0.0.1:8080/tokens \
  -H 'Content-Type: application/json' \
  -d '{"email":"learner@example.test","password":"YOUR_PASSWORD"}'
```

Copy the `token` value from the response into a shell variable:

```sh
export LUXID_TOKEN='PASTE_TOKEN_HERE'
```

Create a todo:

```sh
curl -i http://127.0.0.1:8080/todos \
  -H "Authorization: Bearer $LUXID_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"title":"Learn Active Record"}'
```

Copy the `id` from the create response into `TODO_ID`, then use it in the remaining requests:

```sh
export TODO_ID='PASTE_ID_HERE'
```

```sh
curl -i http://127.0.0.1:8080/todos \
  -H "Authorization: Bearer $LUXID_TOKEN"
curl -i "http://127.0.0.1:8080/todos/$TODO_ID" \
  -H "Authorization: Bearer $LUXID_TOKEN"
curl -i -X PATCH "http://127.0.0.1:8080/todos/$TODO_ID" \
  -H "Authorization: Bearer $LUXID_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"completed":true}'
curl -i -X DELETE "http://127.0.0.1:8080/todos/$TODO_ID" \
  -H "Authorization: Bearer $LUXID_TOKEN"
```

The list, detail, and mutation routes require a bearer token. Add the `Authorization` header to each request after sign-in.

## 9. Where to go next

- Add due dates with a new migration, a `field.integer()` timestamp, validation, and a filter.
- Add pagination with `Todo:where(...):paginate(...)` and return the result with `context:json_page(...)`.
- Add a `close` action and policy rule if you want a dedicated operation instead of changing `completed` through PATCH.
- Try PostgreSQL by setting `LUXID_DATABASE=postgres` in `.env` along with `PGDATABASE`, `PGUSER`, `PGHOST`, and `PGPORT`, then running the same migrations.
- Try MySQL by changing the driver to `mysql`, setting `MYSQLDATABASE`, `MYSQLUSER`, `MYSQLHOST`, and `MYSQLPORT`, and installing LuaSQL's MySQL driver for CLI commands.

The current Luxid engine provides a JSON API backend. Views, HTML forms, and browser sessions are separate work and are not part of this tutorial.
