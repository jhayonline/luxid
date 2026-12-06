# Luxid

Luxid is a planned batteries-included MVC web framework written in Lua. Its ambition is to be one of the fastest backend frameworks while making everyday applications easy to learn, build, and ship.

Luxid takes inspiration from Laravel’s integrated approach to application development. Controllers, views, an Active Record ORM, migrations, authentication, authorization, and validation should work together out of the box. Each common task should have one documented way to do it. A developer or coding agent who understands one feature should be able to find and change the next one by following the same conventions.

## Controllers and routes

Each controller owns its endpoints. Inspired by Axum’s composable routers, a controller exports a `route()` function that returns its routes. The application mounts the returned router under a prefix. Opening the controller shows which URLs it handles and what runs for each one.

This sketch shows a complete issues controller using Luxid’s proposed API.

```lua
local Router = require("luxid.http.router")
local auth = require("luxid.auth.auth")
local Issue = require("issues.model")

local Issues = {}

function Issues.show(context)
    local issue = Issue:find(context.params.id)
    if not issue then
        return context:not_found()
    end

    return context:json({ id = issue.id, title = issue.title })
end

function Issues.create(context)
    local input = context:validate({
        title = { type = "string", required = true, max = 200 },
    })

    local issue = Issue:create({
        title = input.title,
        author_id = context.user.id,
    })

    return context:json({ id = issue.id, title = issue.title }, 201)
end

function Issues.route()
    local routes = Router.new()

    routes:get("/:id", Issues.show)
    routes:post("/", auth.required, Issues.create)

    return routes
end

return Issues
```

Inspired by Salvo, middleware and controller actions share one handler contract. Each takes a single argument named `context`. Luxid calls the handlers from left to right. Returning a response ends the chain. Returning nothing advances to the next handler automatically.

Mounted at `/issues`, the example makes reading an issue public and requires sign-in to create one. On a successful sign-in check, `auth.required` sets `context.user` and Luxid calls `Issues.create`. If the guard returns an unauthorized response, the request ends there.

## Performance goals

The design calls for long-lived workers that load controllers and assemble route matchers and handler chains at startup. Each request gets its own context. A public JSON endpoint should be able to send a response without opening a session or checking out a database connection. Active Record should make related records easy to load together so rendering a list has a predictable query count.

Luxid will judge performance by sustained throughput and p99 latency on both a small JSON route and an authenticated, database-backed endpoint. The goal is for ordinary application code to stay fast as developers put the built-in features to work.

## Creating an application

See [LUXIDCOMMAND.md](docs/LUXIDCOMMAND.md) for the complete CLI reference. The [LuaLS guide](docs/LUALS.md) covers editor completion and project-specific record fields. To use Luxid with a coding agent, see the [coding agent guide](docs/AGENT.md).

If you’re working on Luxid itself, start with the [repository navigation guide](docs/REPONAVIGATION.md).

From the directory where you want to create your app, invoke the Luxid checkout’s `luxid` executable:

```sh
/path/to/luxid/bin/luxid new tracker
cd tracker
luxid gen controller projects
```

The generated app has this layout:

```text
src/
  controllers/
  migrations/
  models/
  requests/
  factories/
  seeders/
  policies/
  jobs/
  tests/
  application.lua
  services/
.env
.env.example
.gitignore
storage/
```

The hidden `.luxid/` directory holds the bundled framework and CLI. Run `luxid` from the app root to use that release. Fresh apps use SQLite at `storage/development.sqlite3`, which is ignored by Git. Generators add controller mounts before the final `return app` in `src/application.lua`.

### Configure environment variables

Luxid creates `.env` from `.env.example` and reads it from the app root before loading the application.

Use one `KEY=value` per line, with one assignment per key. Blank lines and lines beginning with `#` are ignored. Values may be unquoted, single-quoted, or double-quoted; double quotes support `\\`, `\"`, `\n`, `\r`, and `\t`. In unquoted values, whitespace followed by `#` starts a comment. Luxid does not expand `$VARIABLE` references or execute shell syntax. Variables already exported in the shell take precedence over `.env` values. `.env` is ignored by Git; commit `.env.example` and keep credentials in `.env` or your deployment environment.

Use `LUXID_ENV=development` locally and set `LUXID_ENV=production` in deployment. Database settings use `LUXID_DATABASE` and `LUXID_SQLITE_PATH` for SQLite, `PGDATABASE`, `PGHOST`, `PGPORT`, `PGUSER`, and `PGPASSWORD` for PostgreSQL, or `MYSQLDATABASE`, `MYSQLHOST`, `MYSQLPORT`, `MYSQLUSER`, and `MYSQLPASSWORD` for MySQL. Set `LUXID_CACHE_DRIVER=memory` to use process-local caching or `shared` to require the OpenResty shared dictionary. Variables in `.env` are passed into OpenResty, including app-specific settings.

Run `luxid doctor` to check the local runtime and database configuration. Then run `luxid test`, `luxid migrate`, and `luxid dev`. Doctor leaves a missing SQLite database file untouched. After applying the migrations, `curl -i http://127.0.0.1:8080/projects` returns HTTP 200 and `[]`.

### Add accounts to a fresh app

From the generated app directory, run `luxid gen auth`. It creates editable files under `src/models/`, `src/controllers/`, and `src/tests/` and a migration in the configured migration directory. The migration creates the users, credentials, and bearer-token tables. The bundled issues example already owns those tables.

The generator mounts the auth controller at `/` in `src/application.lua`:

```lua
app:mount("/", require("src.controllers.auth").route())
```

New applications already use SQLite. Their `src/application.lua` sets the database driver and file path:

```sh
luxid migrate
luxid user create sam@example.test "Sam"
luxid test
luxid dev
```

To use PostgreSQL instead, set `LUXID_DATABASE=postgres` in `.env` and configure `PGDATABASE`, `PGHOST`, `PGPORT`, and `PGUSER`. Set `PGPASSWORD` only if your server requires it.

For MySQL, set `LUXID_DATABASE=mysql` in `.env` and configure `MYSQLDATABASE`, `MYSQLHOST`, `MYSQLPORT`, and `MYSQLUSER`. Set `MYSQLPASSWORD` when required. OpenResty provides the nonblocking request driver. Install `luasql-mysql` for command-line migrations and `luxid test`:

```sh
luarocks install luasql-mysql
```

The MySQL user needs permission to create and drop databases if you use `luxid test`, which makes a disposable database for the suite. MySQL schema changes may commit individually because MySQL implicitly commits many DDL statements.

Password sign-in uses libsodium. The account commands prompt with terminal echo disabled and also accept a single password line on stdin. Use `luxid user reset-password sam@example.test` for a trusted operator reset. Duplicate email addresses fail atomically, including when the email differs only in case.

| Endpoint | Behavior |
| --- | --- |
| `POST /tokens` | Send `email` and `password` for a bearer token and its Unix expiry time. |
| `GET /me` | Returns the authenticated user’s ID and name. |
| `PATCH /me/password` | Send a bearer token, `current_password`, and the new `password`. Success returns 204 and revokes all of the user’s tokens. |
| `DELETE /tokens/current` | Revokes the bearer token used for the request. |

### Upgrade an app

Run `luxid --version` in the app. To upgrade, stop the server and use the **target release’s CLI**:

```sh
/path/to/new/luxid/bin/luxid upgrade /path/to/tracker
cd /path/to/tracker
luxid --version
luxid test
```

Luxid stages the engine and CLI under `.luxid/releases/` and switches a single link to activate the pair. Keep the hidden `.luxid` directory when copying or deploying an app. The first upgrade of an older flat scaffold retains its original engine and CLI under `.luxid/legacy/`. Generated controllers, models, and migrations belong to the app and stay in their original locations. Apply any application migrations with `luxid migrate` before restarting. Repeating an upgrade to identical framework files leaves the active release in place.

Use `luxid.*` imports in new code, such as `require("luxid.validation.validation")`. Luxid still resolves existing `engine.*` imports when it loads the app.

### Typed fields, queries, and migrations

Declare booleans with `field.boolean()` and integers with `field.integer()`. Request validation accepts JSON booleans and signed 32-bit integers directly, including `false` and `0`:

```lua
local input = context:validate({
    done = { type = "boolean", required = true },
    priority = { type = "integer", min = 0, max = 5, required = true },
})
return context:json(Task:create(input), 201)
```

Use `Task:select("id", "done"):where("done", false):all()` for a projection. Include `id` for pagination, updates, and deletion, and include the foreign key for an eager-loaded relationship. Calling `task:delete()` deletes by primary key and returns whether a row was removed.

For an existing table, add one column per call. Declare a foreign key on its column and use a named unique index for an existing table:

```lua
function migration.up(schema)
    schema:add_column("tasks", function(columns)
        columns:integer("owner_id"):nullable():references("users", "id")
    end)
    schema:add_column("tasks", function(columns)
        columns:boolean("done"):default(false)
    end)
    schema:create_index("tasks", { "owner_id", "title" }, { name = "tasks_owner_title", unique = true })
end

function migration.down(schema)
    schema:drop_index("tasks_owner_title")
    schema:drop_column("tasks", "done")
    schema:drop_column("tasks", "owner_id")
end
```

In a new table, use `columns:string("email"):unique()` for a unique column. Add `{ on_delete = "cascade" }` as the third argument to `references` when child rows should be deleted with their parent.

## Running the first controller

The issues example uses a PostgreSQL-backed model. Its controller declares `GET /issues/:id` and reads the matched segment from `context.params.id`. Each request receives its own parameter table. A literal segment takes priority when both routes match.

Run these commands from the repository root. Use a local development database and a database user with permission to create tables. Install pgmoon 1.16 or later for your LuaJIT environment, plus LuaSocket for command-line use. SCRAM password authentication also needs a crypto provider supported by pgmoon. [pgmoon installation and dependencies](https://github.com/leafo/pgmoon#dependencies)

```sh
createdb luxid_dev
./bin/luxid migrate
luajit -e 'local Issue = require("examples.issues.model"); local issue = Issue:create({title = "First issue"}); print(issue.id, issue.title, issue.status)'
```

Run app commands from the application root. Use `luxid gen <thing>` to generate files, `luxid <action>` for everyday operations, and `luxid <area> <action>` for grouped operations such as jobs. Commands that need the app load `src/application.lua`. The checkout’s `src/application.lua` loads the issues example. Set `app.migrations_dir` to the directory containing the numbered migration files. New apps use `src/migrations`, and the issues example uses `examples/issues/migrations`.

| Command | Behavior |
| --- | --- |
| `luxid --version` | Prints the installed framework version. |
| `/path/to/release/luxid upgrade tracker` | Installs the engine and CLI from that local release into the app. |
| `luxid gen auth` | Generates the user model, auth controller, migration, and request test for a fresh app. |
| `luxid user create <email> <name>` | Provisions a user and reads the password from the terminal or stdin. |
| `luxid user reset-password <email>` | Replaces the password and revokes all bearer tokens for that user. |
| `luxid new tracker` | Creates a standalone application directory. |
| `luxid gen controller projects` | Generates a model, controller, request test, and create-table migration. |
| `luxid dev [--port <port>]` | Starts the development server with HTTP hot reload and runs the app's configured queue workers. |
| `luxid test` | Discovers and runs feature request tests in a disposable database. |
| `luxid gen request create_todo` | Creates a reusable validation definition under `src/requests/`. |
| `luxid gen factory todos` | Creates `src/factories/todos.lua` for the model backed by the `todos` table. |
| `luxid gen seeder demo` | Creates `src/seeders/demo.lua` for a named data setup. |
| `luxid seed [name]` | Runs the named seeder against the configured database. Defaults to `database`. |
| `luxid doctor` | Checks the app configuration, OpenResty, required Lua modules, and database connectivity. |
| `luxid repl` | Opens an interactive Lua session with the app, database, and discovered feature models loaded. |
| `luxid tokens prune` | Deletes expired bearer tokens from the configured database and prints the number removed. |
| `luxid routes` | Lists mounted methods and full paths in path and method order. Works without a database connection. |
| `luxid gen migration add_priority_to_issues` | Creates the next `YYYYMMDD_NNN_add_priority_to_issues.lua` with empty `up(schema)` and `down(schema)` functions. Works offline. |
| `luxid migrate` | Applies pending migrations to the configured database. |
| `luxid migrate rollback` | Runs the latest applied migration’s down function. |
| `luxid gen job <name>` | Generates a job handler and creates the queue migration if needed. |
| `luxid gen queue-migration` | Generates the queue migration for apps that define jobs by hand. |
| `luxid jobs work [--queue <name>]` | Runs a worker for the selected queue. |
| `luxid jobs failed` / `luxid jobs retry <id>` | Lists failed jobs or returns one to the queue. |
| `luxid gen schedule` | Generates the schedule file and supporting migrations. |
| `luxid schedule run` | Queues jobs that are due in the current scheduling pass. |

Run `luxid gen controller projects` with a lowercase plural name such as `projects` or `project_tasks`. The command creates `src/controllers/projects.lua`, `src/models/projects.lua`, `src/tests/projects.lua`, and a numbered `create_projects` migration. It mounts the controller at `/projects` in `src/application.lua`:

```lua
app:mount("/projects", require("src.controllers.projects").route())
```

Run `luxid test` to check the mounted feature. The generated endpoint returns the first 50 records ordered by ID. A fresh table returns `[]`.

If the development server finds unapplied migrations, it prints how many are pending and keeps running. Run `luxid migrate` from the app root to apply them. The startup check only reads migration history and leaves a missing SQLite database file untouched.

### Run the app locally

```sh
luxid dev
```

The server listens at `http://127.0.0.1:8080` and reloads when Lua or config files change. Choose a different port with `luxid dev --port 8081`.

To run workers alongside the server, add `dev = { queues = { "default", "mail" } }` to the options passed to `App.new` in `src/application.lua`. Apply pending migrations with `luxid migrate` before starting workers. Luxid starts one worker for each listed queue and stops the group on Ctrl-C or when a child process exits. Restart the command to load edits to job handlers.

### Inspect the local database

Run `luxid repl` from the app root. Luxid loads `.env`, `src/application.lua`, and model modules under `src/models/`:

```lua
luxid> models.issues:count()
0
luxid> models.issues:order_by("id", "desc"):limit(10):all()
{}
luxid> db.query("SELECT name FROM users ORDER BY id")
{}
luxid> exit
```

The prompt exposes `app`, `db`, and a `models` table keyed by feature directory, such as `models.issues`. It accepts one Lua statement or expression per line and prints returned values as readable tables. Global assignments persist between lines. Database writes are allowed, so treat `db.query` and model write methods like normal application code.

See [REPL.md](docs/REPL.md) for the complete command guide, supported model and SQL operations, and prompt limitations.

### Reuse request validation

Run `luxid gen request create_todo` and put the rules in `src/requests/create_todo.lua`:

```lua
local Validation = require("luxid.validation.validation")

return Validation.define({
    title = { type = "string", required = true, max = 200 },
})
```

In the controller, load the definition with `local CreateTodo = require("src.requests.create_todo")` and call `context:validate(CreateTodo)`. For a PATCH definition, pass `{ partial = true }` as the second argument to `Validation.define`. Missing fields are then optional and unknown fields are rejected. Small actions can keep passing inline rule tables to `context:validate`.

### Factories and seeders

Run `luxid gen factory todos` and define defaults in `src/factories/todos.lua`. Luxid finds the factory by the model's table name. Each call increments the sequence for that model within the current process.

```lua
return function(sequence)
    return { title = "Todo " .. sequence, completed = false }
end
```

In tests, use `Todo:factory():make({ completed = true })` to build a table of attributes, or `Todo:factory():create({ completed = true })` to insert a record through the model. Overrides replace the defaults for that call.

Run `luxid gen seeder demo` to create `src/seeders/demo.lua`. Return a function that prepares the data your app needs. For example, assuming the Todo model has a `title` and a `completed` field:

```lua
local Todo = require("src.models.todos")

return function()
    if not Todo:where("title", "Welcome"):exists() then
        Todo:factory():create({ title = "Welcome" })
    end
end
```

Run `luxid migrate` before `luxid seed demo`. Running `luxid seed` without a name invokes `src/seeders/database.lua`. Seeders write to the configured database each time you run them, so put any duplicate checks you need in the seed function.

### Cache values

Require `luxid.cache.cache` where it is needed. The API is `get`, `put`, `remember`, `delete`, and `clear`:

```lua
local cache = require("luxid.cache.cache")

local issue = cache.remember("issues:42", 60, function()
    local record = Issue:find(42)
    if not record then return nil end
    return { id = record.id, title = record.title, status = record.status }
end)

cache.put("app:banner", { text = "Maintenance at 22:00" }, 300)
local banner = cache.get("app:banner")
cache.delete("issues:42")
```

Expiration is in seconds and must be positive; omit it for a value without a time limit. `get` returns `nil` on a miss. `remember` calls its function only on a miss and stores a non-`nil` result. Use JSON-compatible values when running under OpenResty; the shared backend serializes through `cjson.safe`, so cached model records return as plain data without model methods or relationship metatables. The local memory backend keeps Lua values directly.

Under OpenResty, Luxid uses the `luxid_cache` shared dictionary, which is shared by workers on that server and has a 16 MB limit. Outside OpenResty, such as in the REPL, Luxid uses a process-local memory cache capped at 1,000 keys. Set `LUXID_CACHE_DRIVER=memory` to force process-local storage or `LUXID_CACHE_DRIVER=shared` to require the OpenResty shared dictionary. The shared dictionary is local to one server instance; separate machines do not share entries. `clear()` clears the selected backend. Concurrent misses may run the `remember` function more than once.

### Allow a frontend on another origin

Set `cors` in the options passed to `App.new` in `src/application.lua`:

```lua
cors = {
    origins = { "http://localhost:5173", "https://app.example.com" },
    allow_headers = { "Content-Type", "Authorization" },
    expose_headers = { "Retry-After" },
    max_age = 600,
},
```

Use exact origins with a scheme and an optional port. Add `credentials = true` for credentialed requests from listed origins. Use `origins = { "*" }` for a public API without credentialed CORS. Luxid answers `OPTIONS` preflights automatically for matching routes and allows only the configured request headers. It sends `Vary: Origin` so caches can distinguish responses for different origins. Ordinary requests from other origins receive no CORS permission header. Keep auth and policies on protected routes. [CORS behavior in browsers](https://developer.mozilla.org/en-US/docs/Web/HTTP/Guides/CORS)

### Rate limit a route

Create a limiter once and use it in a route's handler list:

```lua
local RateLimit = require("luxid.http.middleware.rate_limit")
local write_limit = RateLimit.new({
    name = "todo_writes",
    limit = 30,
    window = 60,
    key = function(context) return context.user.id end,
})

routes:post("/", auth.required, write_limit, Todos.create)
```

The window is measured in seconds and starts at the first request for each key. Omit `key` to count by client IP. Requests beyond the limit return `429 Too Many Requests` with `Retry-After` in seconds. Reuse one limiter across routes to share their quota. Give independent quotas different names. On OpenResty, workers in one server share counters through `luxid_rate_limits`. Add `lua_shared_dict luxid_rate_limits 2m;` to the `http` block if you use a custom Nginx config. Local in-process tests keep counters in memory.

### Bind route parameters to models

Use `Router.bind` in a route's handler list to resolve an ID to a record. Put authentication first on private routes.

```lua
routes:get("/:todo", auth.required, Router.bind("todo", Todo), function(context)
    local todo = context.models.todo
    context:authorize("view", todo)
    return context:json(todo)
end)
```

A missing or invalid ID returns `404`. In the action, `context.models.todo` holds the record and `context.params.todo` still holds the URL value. The binding runs where you place it in the handler list, so earlier middleware can reject the request before the database lookup.

### Authorize actions on a record

Create `src/policies/todos.lua` to add rules for the model in `src/models/todos.lua`. Luxid pairs the files by name at startup.

```lua
return {
    edit = function(user, todo)
        return user.id == todo.user_id
    end,
}
```

Call `context:authorize("edit", todo)` in the controller before updating the record. Luxid passes the authenticated user and record to the rule. A missing user, policy, or rule returns `403 Forbidden`, as does any rule result other than `true`. An explicit `app:policy(model, rules)` registration takes precedence over the matching file.

### Queue background jobs

Generate a job and apply the queue migration:

```sh
luxid gen job refresh_report
luxid migrate
```

The first job generator creates the queue migration in the app's migrations directory. Later jobs reuse it. If your app uses an explicit migration list, include the migration that creates the jobs table in that list. Put the job logic in `src/jobs/refresh_report.lua` and return a function that accepts the JSON-compatible payload. For example, an app with a reports service could use:

```lua
local Reports = require("src.services.reports")

return function(payload)
    Reports.refresh(payload.report_id)
end
```

Push work from a controller or another part of the app. `delay` is measured in seconds, and failed jobs retry with exponential backoff up to `attempts` times:

```lua
local Jobs = require("luxid.queue.jobs")

Jobs.push("refresh_report", { report_id = 42 }, {
    queue = "reports",
    delay = 10,
    attempts = 5,
})
```

Start a worker for the matching queue:

```sh
luxid jobs work --queue reports
```

Run one available job and exit with `--once`. Run multiple worker processes to process jobs concurrently. Workers claim jobs with database locks and a five-minute lease; if a worker stops before finishing, another worker can reclaim the job after the lease expires. Handlers should be safe to run more than once, since a worker can stop after performing an action but before recording completion. For long work, call `Jobs.heartbeat()` from the handler periodically to renew its lease.

The worker loads a job file the first time it claims a job with that name and keeps the handler until the worker restarts. Existing handlers registered with `Jobs.register` still take precedence.

Inspect permanently failed jobs with `luxid jobs failed`, and put one back on the queue with `luxid jobs retry <id>`. Job records, including the last error, remain available until manually retried or removed from the database.

### Schedule recurring jobs

```sh
luxid gen schedule
luxid migrate
```

Declare recurring jobs in `src/schedule.lua`. Each task has a unique name and a job name that matches its worker handler.

```lua
return {
    { name = "refresh_reports", job = "refresh_report", every = 3600,
        queue = "reports", payload = { report_id = 42 } },
    { name = "daily_digest", job = "send_digest", daily_at = "02:30", queue = "mail" },
}
```

Run `luxid schedule run` for one scheduling pass. For recurring operation, have cron call it from the app root, and run `luxid jobs work --queue reports` for the reports queue or `luxid jobs work --queue mail` for mail. `every` takes seconds. `daily_at` uses UTC. A pass considers the current time slot and does not replay earlier slots. The database lets concurrent scheduler processes queue each named task once per slot. Use a scheduler interval short enough for the timing you need.

### Upload and store files

Use `context:upload("file")` in a controller that accepts `multipart/form-data`. It returns the bytes as `data`, the byte count as `size`, and the client-supplied `filename` and `content_type`. Choose storage keys on the server and treat those two metadata fields as untrusted.

```lua
local Storage = require("luxid.storage.storage")

function Attachments.store(context)
    local file = context:upload("file", { max_bytes = 2 * 1024 * 1024 })
    local key = "attachments/" .. context.user.id .. "/latest.bin"
    assert(Storage.disk():put(key, file.data))
    return context:json({ size = file.size }, 201)
end

function Attachments.show(context)
    local key = "attachments/" .. context.user.id .. "/latest.bin"
    local bytes, err = Storage.disk():get(key)
    if err == "not found" then
        return context:json({ error = "File not found" }, 404)
    end
    return context:download(assert(bytes, err), "attachment.bin")
end
```

Mount these actions behind auth middleware so `context.user` is set. Submit the file with `curl -F 'file=@report.bin'` and the route's normal bearer token. The bundled server accepts multipart requests up to 8 MiB including form overhead. JSON requests still have a 64 KiB limit. Uploads and downloads are buffered as Lua strings.

The local disk stores files privately under `storage/files/`. Set `LUXID_STORAGE_PATH` in `.env` to change the default root, or use `Storage.local_disk(path)` for a separate disk. `put(key, data)` replaces an existing key atomically. `get(key)` returns bytes, and `delete(key)` returns whether a file was removed. Read, write, and delete errors return `nil, error`. Files become accessible over HTTP only through a route you mount.

### Send email

Require `luxid.mail.mail` and call `send` with a recipient, subject, and a plain-text body, an HTML body, or both:

```lua
local mail = require("luxid.mail.mail")

local sent, err = mail.send({
    to = "member@example.test",
    subject = "Your account is ready",
    text = "Your account has been created.",
    html = "<p>Your account has been created.</p>",
})

if not sent then
    ngx.log(ngx.ERR, "email delivery failed: ", err)
    return context:json({ error = "Email could not be sent" }, 503)
end
return context:no_content()
```

Configure `MAIL_HOST`, optional `MAIL_PORT` (default `587`), `MAIL_FROM`, and optional `MAIL_USERNAME`/`MAIL_PASSWORD` in `.env`. `MAIL_TLS` defaults to `starttls`; use `implicit` for TLS-on-connect servers, commonly port `465`. `MAIL_TLS=none` is available for a trusted local SMTP relay and cannot be combined with authentication. Set `MAIL_TIMEOUT` in milliseconds (default `10000`). OpenResty needs a DNS resolver to connect to SMTP hostnames; configure `LUA_DNS_RESOLVER` with one or more resolver IP addresses reachable from the machine running Luxid, or use an IP address for `MAIL_HOST`. TLS certificate verification is enabled; set `LUA_SSL_TRUSTED_CERTIFICATE` to a readable CA bundle path if the system trust certificates are not available to OpenResty.

For example, local configuration might contain:

```dotenv
MAIL_HOST=smtp.example.test
MAIL_PORT=587
MAIL_TLS=starttls
MAIL_USERNAME=app-user
MAIL_PASSWORD=replace-with-a-secret
MAIL_FROM=notifications@example.test
LUA_SSL_TRUSTED_CERTIFICATE=/path/to/ca-bundle.pem
LUA_DNS_RESOLVER=1.1.1.1
```

The same `mail.send` works in a controller or in a standalone job worker. HTTP requests use OpenResty cosockets. Standalone workers need a system libcurl with SMTP and TLS support. In a worker, `MAIL_TIMEOUT` caps the entire send in milliseconds, and `LUA_SSL_TRUSTED_CERTIFICATE` can override libcurl's default CA trust.

To send email in the background, run `luxid gen job send_receipt` and add this handler in `src/jobs/send_receipt.lua`:

```lua
local Mail = require("luxid.mail.mail")

return function(payload)
    assert(Mail.send({
        to = payload.email,
        subject = "Your receipt",
        text = "Your order has been received.",
    }))
end
```

Apply the queue migration with `luxid migrate`. In the controller, queue the job with `Jobs.push("send_receipt", { email = order.email }, { queue = "mail" })`, then run `luxid jobs work --queue mail`. `Mail.send` returns `true` once the SMTP server accepts the message, or `nil, error` on failure. The handler raises that error so the worker retries the job.

After generating a controller, auth module, or migration, Luxid prints the files it created and the commands to run next. Controller and auth generators also print the URL prefix they mounted.

Rolling back the fifth issues migration drops sign-in credentials and preserves existing users and bearer tokens. Rolling back the fourth migration drops the listing index. Rolling back the author migration removes the author links and users table. Rolling back the initial migration drops the issues table and its rows.

The `Issue` model supports `create`, `find`, and record-level `update`. The example’s `issue:close()` updates its status. To clear a nullable field explicitly, pass `Model.NULL`. Wrap related writes in `Database.transaction(function() ... end)` to share one connection in the calling coroutine and roll back the group on failure.

`GET /issues` returns open issues ordered by descending integer ID, 20 per page:

```lua
local page = Issue:where("status", "open")
    :with("author")
    :paginate({ after = context.query.after, per_page = 20 })
```

The response contains `data` and `next_cursor`. Pass the returned cursor unchanged to `GET /issues?after=<cursor>`. The last page has a JSON `null` cursor, and an empty page is `{"data":[],"next_cursor":null}`. Malformed or repeated cursors return 400. Newer inserts appear on a fresh first page and do not shift the boundary of an ongoing traversal.

`paginate` applies its own order and limit, fetches one extra row to detect another page, and eager-loads only the returned records. The issues model declares `belongs_to("author", { model = "User", foreign_key = "author_id" })`. For a page with assigned authors, `:with("author")` fetches every distinct author in one additional query. Issues with no author return `nil` for the loaded relationship. Reading an unloaded relationship raises an error. The reverse `user:issues()` returns a lazy query scoped to that user’s ID. Load the related model modules at application startup so named relationships can resolve.

A scoped query can also fetch one record, check for a match, or count matches:

```lua
local open = user:issues():where("status", "open")
local newest = open:order_by("id", "desc"):first()
local has_open_issues = open:exists()
local open_count = open:count()
```

Each call preserves the original query and respects its limit. For an empty result, these methods return `nil`, `false`, and `0`, respectively. Use `order_by` to specify which record comes first. Only record-returning methods load relationships requested with `with`.

With OpenResty on your PATH and pgmoon on its Lua module path, run the development server from the application root:

```sh
./bin/luxid dev
```

Request `http://127.0.0.1:8080/issues/1` from another terminal. `luxid dev` checks Lua and OpenResty config files every half second and reloads the server when they change. The watcher skips `storage/`. Use `./bin/luxid dev --port 18081` to choose a different port.

Substitute the ID printed at creation in the issue detail URL. The controller returns 404 for a missing record. OpenResty workers reuse connections through a pool capped at ten per worker, with up to twenty waiting callers.

### Indexing the issues listing

The fourth issues migration creates `issues_status_id_idx` on `(status, id)`. A backward scan can serve both the first page and a later page filtered by `id < cursor`. The migration declares column order explicitly:

```lua
schema:create_index("issues", { "status", "id" }, { name = "issues_status_id_idx" })
```

Roll it back with `schema:drop_index("issues_status_id_idx")`. With the development PostgreSQL connection configured, run `luajit benchmarks/workloads/issues/issues-index.lua` to compare plans before and after this migration. It seeds temporary tables with 100,000 issues (1% open), warms each page query, and prints the median run of five `EXPLAIN (ANALYZE, BUFFERS)` samples. Both queries fetch 21 rows to match the pagination lookahead.

### Creating an issue over HTTP

Run the migrations and install libsodium for password sign-in (`brew install libsodium` on macOS). A trusted provisioning script can enable sign-in for an existing user:

```lua
local auth = require("luxid.auth.auth")
auth.add_credentials(user.id, email, password)
```

`POST /tokens` accepts a JSON object containing `email` and `password`. Success returns `201` with `{"token":"…","expires_at":1802592000}`. The expiry is a Unix timestamp in seconds. Tokens last 30 days from issuance and expire at that exact second. The sixth migration gives existing tokens 30 days from migration time. An unknown email or incorrect password returns `401` with the same error message. Emails are trimmed and lowercased. Passwords are case-sensitive and stored as salted Argon2id hashes in a separate credentials table. The included OpenResty configs use a dedicated thread pool for password verification. Existing trusted callers can still issue a bearer token with `auth.issue(user.id)`.
The tokens controller allows ten sign-in attempts per client IP in the 60 seconds starting with its first attempt. All attempts count, including successful sign-ins and malformed requests. Further attempts receive `429` with a `Retry-After` header in seconds, before the controller reads the body or verifies a password. OpenResty workers share the counters through `lua_shared_dict luxid_sign_in 1m;`. The limiter uses the Nginx remote address. Behind a reverse proxy, configure Nginx’s real IP handling for your trusted proxy so users have distinct limits.

To revoke the token used by a client, send `DELETE /tokens/current` with its bearer header. Success returns `204 No Content`. Future requests using that token receive 401, and other tokens for the same user stay active. Put the issued value in the local shell variable `LUXID_TOKEN` and send a JSON request:

```sh
curl -i http://127.0.0.1:8080/issues \
  -H "Authorization: Bearer $LUXID_TOKEN" \
  -H 'Content-Type: application/json' \
  -d '{"title":"Fix the signup form"}'
```

A successful request returns 201 and assigns the authenticated user as the author. Missing or invalid credentials return 401. The action reads the body after authentication, accepts a JSON object, and requires a nonblank title of at most 200 Unicode code points. Invalid JSON returns 400, an unsupported media type returns 415, and field validation errors return 422 with an `errors` object keyed by field name.

### Editing an issue

Send `PATCH /issues/:id` with the author’s bearer token and a JSON object containing `title`, `description`, or both. Omitted fields keep their current values. A supplied title must be nonblank and at most 200 Unicode code points. A description can be a string or JSON `null` to clear it. Unknown fields, including `author_id` and `status`, produce 422 and leave the issue unchanged. An empty object returns the current issue without an update. On success the response is 200 and includes the description when set. Another user receives 403.

### Closing an issue

Send `POST /issues/:id/close` with the author’s bearer token. The action calls `context:authorize("close", issue)`. The policy in `examples/issues/policy.lua` compares the authenticated user’s ID with the issue’s author ID. The action holds a row lock through authorization and the update so concurrent closes see the latest status.

The author receives the closed issue with status 200, including on a retry. An anonymous request receives 401, another user receives 403, and an authenticated request for a missing issue receives 404.

## Testing a controller

New apps use SQLite at `storage/development.sqlite3`. Set `LUXID_SQLITE_PATH` to override that path for a process; `LUXID_DATABASE=sqlite` selects SQLite explicitly. `luxid test` creates a temporary SQLite file when the app is configured for SQLite. SQLite database operations are synchronous and occupy the calling worker.

For PostgreSQL, run `luxid test` from the application root with pgmoon, `createdb`, and `dropdb` installed. The configured PostgreSQL user needs permission to create databases. The runner creates a database for the suite, applies the application’s migrations, runs each `src/tests/*.lua` in its own LuaJIT process, and drops the shared test database on success or failure. MySQL apps use LuaSQL's MySQL driver and require a database user with permission to create and drop databases. Each failure includes the test file and Lua error. A failed test or migration makes the command exit nonzero.

Use `Test.client()` to load the current application and call its routes in the same Lua process. Pass an app explicitly with `Test.client(app)` when the test builds its own. The client runs the real middleware, model calls, and policies. A bearer client keeps its own credential, so the original client stays anonymous.

```lua
local Test = require("luxid.testing.test")
local client = Test.client()
local sam = client:bearer(sam_token)
local lee = client:bearer(lee_token)

local created = sam:post("/issues", { title = "Original title" })
assert(created.status == 201)
local path = "/issues/" .. created.body.id
assert(lee:patch(path, { title = "Changed by Lee" }).status == 403)
assert(client:get(path).body.title == "Original title")
assert(sam:patch(path, { title = "Changed by Sam" }).status == 200)
```

Pass request bodies as Lua objects and use `Test.NULL` for an explicit JSON null. Pass query parameters separately, for example `client:get("/issues", { after = cursor })`. Responses expose the dispatcher’s status and Lua body. Use a migrated test database for persistence tests. The HTTP smoke test also runs `tests/integration/issues-client.lua` inside its disposable database.

### Fake mail, jobs, and storage

Wrap an in-process request in `Test.with_fakes` to capture its side effects. For example, if `POST /orders` sends a confirmation, queues a receipt, and saves a file:

```lua
local Test = require("luxid.testing.test")
local client = Test.client()

Test.with_fakes(function(fakes)
    local response = client:post("/orders", { email = "buyer@example.test" })
    assert(response.status == 201)
    assert(fakes.mail.sent[1].to[1] == "buyer@example.test")
    assert(fakes.jobs.pushed[1].name == "send_receipt")
    assert(fakes.storage:disk():get("orders/confirmation.txt") ~= nil)
end)
```

Pass `{ mail = true }` before the callback to fake only mail. Mail captures contain a recipient list, subject, and message bodies. Job captures contain the name, payload, queue, attempts, and delay. The storage fake supports reads, writes, and deletes in memory. Pass a custom local disk to `fakes.storage:disk(disk)` to inspect its files. Fakes apply to the current coroutine for the duration of the callback and are restored even if it raises.

Unexpected request failures return HTTP 500. In development (the default), the JSON response keeps `error: "Internal server error"` and adds a plain-language `message`, the original `detail`, a likely next step in `hint`, and a `traceback`. Luxid also logs the method, path, and traceback to the OpenResty error log or standard error. Known database errors include guidance about migrations, credentials, and connectivity. Set `LUXID_ENV=production` to return only the generic error and keep internal details private. Validation and authorization failures keep their own status and response body.

## Checks and benchmarks

Run `./tests/e2e/generated-backend.sh` for the fresh-app auth, typed record, and upgrade workflow on a disposable SQLite database.

From the checkout root, run `. scripts/lua_path.sh` before invoking LuaJIT directly. Run `luajit tests/integration/dispatch.lua` for routing and `PGDATABASE=luxid_test luajit tests/unit/database/models.lua` for database driver-contract tests. The latter uses a test double and checks SQL, parameter values, transactions, and migration history. With pgmoon and a reachable development database, run `luajit tests/integration/postgres.lua` to exercise the migration and controller against PostgreSQL inside a temporary schema.

Run `./tests/e2e/serve.sh` to generate a projects controller, migrate a disposable database, and check its HTTP response through `luxid dev`. It uses port 18082 by default.

For a full HTTP smoke test, run `./tests/e2e/issues-http.sh` with LuaJIT, LuaSocket, pgmoon, OpenResty, and a reachable PostgreSQL development server. The script creates and removes its own database and uses port 18081. It verifies migration replay, persistence across connections, and the detail and list responses. Run `luajit tests/e2e/agent-mcp.lua` to verify the agent tools and MCP protocol.

To benchmark the HTTP path, run `./benchmarks/run.sh` on macOS or Linux with LuaJIT, LuaSocket, OpenResty, and Cargo. The Lua runner builds the Rust HTTP load generator and starts one OpenResty worker on a temporary port. It checks that a bare Lua handler and a database-free Luxid controller return the same JSON. Each endpoint gets a five-second warm-up and a thirty-second sample at 32 connections. The output includes requests per second, p99 latency, response status counts, transport errors, and worker RSS.

### Authenticated write benchmark

Run `./benchmarks/workloads/issues/issues-write.sh` for authenticated HTTP writes against a disposable SQLite file in WAL mode. The benchmark uses one OpenResty worker, LuaJIT with the SQLite 3.35+ and OpenSSL crypto shared libraries, LuaSocket, and Cargo to build the HTTP load generator. Port 18083 must be free. For PostgreSQL, pass `--postgres` and configure pgmoon and PostgreSQL client tools for a role that can create databases.

SQLite runs at 1, 8, and 32 connections. PostgreSQL runs at 1, 8, and 30 connections to fit its ten pooled connections and twenty waiting slots. Each level starts with an empty issues table, 256 warm-up writes, then 4,096 measured writes. Writes per second counts successful 201 responses over elapsed wall time. P99 is the 99th percentile duration of a successful request. Each batch checks the change in row count against successful responses and requests sent.

For an in-process SQLite measurement, run `./benchmarks/workloads/issues/issues-write.sh --sqlite-dispatch`. Independent LuaJIT processes share the same database file and call the mounted issues controller through the Luxid test client. This measures dispatch, bearer authentication, validation, Active Record, and SQLite writes. HTTP transport and JSON encoding are outside the timed path. Warm-up and measured batches start separate processes.

One local macOS arm64 dispatch run recorded the following baseline. Every measured batch returned 4,096 successful responses and added 4,096 rows.

| Lua processes | Successful writes/s | Dispatch p99 |
| ---: | ---: | ---: |
| 1 | 16,160 | 0.11 ms |
| 8 | 4,564 | 13.79 ms |
| 32 | 3,742 | 52.64 ms |

The release verification guide covers fresh-app HTTP tests, two-worker isolation, PostgreSQL pool saturation, and matched workloads for Luxid and Lapis. It includes the SQLite dispatch baseline and commands for producing a live HTTP report. [Release verification guide](benchmarks/release/README.md)
