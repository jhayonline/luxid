# Luxid architecture

Luxid is a Lua backend framework that runs on LuaJIT and OpenResty. This document describes the implementation in this repository at version `0.1.0-dev.1`. It focuses on the code that exists today; planned features such as HTML views and browser sessions are not implemented here.

## 1. Design at a glance

Luxid combines a small request runtime with application-owned controllers, models, and migrations:

- A controller owns the routes it handles and returns a `Router` from `route()`.
- `src/application.lua` mounts routers under URL prefixes and registers model policies.
- A handler and middleware both receive one `context` argument.
- A handler returns a response table to finish the request. Returning `nil` passes control to the next handler.
- Models are declared with typed fields and use the Active Record API for querying and persistence.
- Migrations create or change the application's database schema.
- Jobs are stored durably in the configured database and claimed by independent worker processes.
- PostgreSQL and MySQL are server database options. SQLite is the default for new apps and is available for local development and tests.

```mermaid
flowchart TD
    CLI[luxid CLI] -->|dev| SH[scripts/serve.sh]
    SH --> OR[OpenResty worker]
    OR --> APP[src/application.lua loaded at startup]
    APP --> MOUNT[Mounted controller routers]
    MOUNT --> MATCH[Prebuilt exact and dynamic route indexes]
    MATCH --> CTX[Fresh context for request]
    CTX --> MW[Middleware and controller handlers]
    MW -->|Model calls| DB[engine.database.database]
    DB --> PG[pgmoon / PostgreSQL]
    DB --> MY[resty.mysql / MySQL]
    DB --> SQ[SQLite FFI adapter]
    MW --> RESP[Response table]
    RESP --> JSON[engine.runtime.openresty encodes JSON]
```

## 2. Repository layout

`src/application.lua` is the app loaded by application commands run from this checkout. It points to `examples/issues`. New apps use `src/application.lua` alongside `src/controllers/`, `src/models/`, `src/policies/`, `src/migrations/`, `src/jobs/`, `src/tests/`, and `src/services/`. The checkout keeps the engine in `src/engine/`, the executable in `bin/luxid`, and shell helpers in `scripts/`. Generated apps bundle these framework files under `.luxid/current/`.

### Application files

| Path | Responsibility |
| --- | --- |
| `src/application.lua` | Creates the app, chooses its migration directory, registers policies, and mounts controllers. |
| `examples/issues/controller.lua` | Defines the issue JSON routes and their actions. |
| `examples/issues/model.lua` | Declares the Issue fields, author relationship, and `close()` behavior. |
| `examples/issues/policy.lua` | Allows only the author to edit or close an issue. |
| `examples/issues/migrations/` | Numbered migrations for issues, authors, tokens, indexes, credentials, and token expiry. |
| `examples/tokens/controller.lua` | Defines sign-in, revocation, and password-change endpoints. |
| `examples/users/model.lua` | Declares the user model used by the examples. |

### Engine modules

| File | Responsibility |
| --- | --- |
| `bin/luxid` | Parses commands and delegates app commands to the project's active bundled release when one exists. |
| `src/engine/VERSION` | Version string printed by `luxid --version`. |
| `src/engine/auth/account.lua` | Creates or resets an account from the CLI using a password read from stdin. |
| `scripts/account.sh` | Prompts for a password without terminal echo, then starts the Lua account command. |
| `src/engine/core/app.lua` | App builder, route mounting and indexing, request context, middleware chain, dispatch, and policy checks. |
| `src/engine/http/middleware/cors.lua` | Compiles origin and header rules, answers matching preflights, and adds CORS headers to application responses. |
| `src/engine/http/middleware/rate_limit.lua` | Provides named fixed window middleware with shared OpenResty counters or local test counters. |
| `src/engine/auth/auth.lua` | Password provisioning and verification flow, bearer-token creation and validation, revocation, expiry, and pruning. |
| `src/engine/auth/password.lua` | Loads libsodium and provides password hashing and verification. |
| `src/engine/cache/cache.lua` | Provides get/put/delete/remember/clear over an OpenResty shared dictionary or bounded process-local memory. |
| `src/engine/mail/mail.lua` | Composes SMTP messages and uses OpenResty cosockets in HTTP or the worker transport in the CLI. |
| `src/engine/mail/mail_worker.lua` | Sends SMTP from standalone workers through libcurl with TLS and host verification. |
| `src/engine/storage/storage.lua` | Stores binary data on a private local disk. Resolves relative keys without following symlink entries and publishes writes by rename. |
| `src/engine/storage/upload.lua` | Parses multipart request bodies and extracts named files with their metadata and bytes. |
| `src/engine/queue/jobs.lua` | Generates and loads job handlers by filename, serializes payloads, enqueues durable jobs, claims work with database locks, retries failures, and lists or requeues failed jobs. |
| `src/engine/queue/worker.lua` | Runs registered handlers, completes or retries claimed jobs, and polls the selected queue. |
| `src/engine/scheduling/schedule.lua` | Reads scheduled jobs, computes UTC time slots, and records each slot in the same transaction that queues its job. |
| `src/engine/database/database.lua` | Chooses a database adapter, binds parameters, checks out connections, and provides coroutine-scoped transactions. |
| `src/engine/cli/doctor.lua` | Checks the application configuration, runtime dependencies, and configured database without creating a new SQLite file. |
| `src/engine/cli/agent.lua` | Provides the bundled agent guides and read-only project inspection commands. |
| `src/engine/cli/agent_mcp.lua` | Serves the local MCP protocol over standard input and output. |
| `src/engine/cli/agent_inspect.lua` | Loads current app state in a separate process for each MCP inspection. |
| `src/engine/cli/output.lua` | Formats CLI results, help, and errors with terminal-aware styling. |
| `src/engine/core/env.lua` | Reads app-root `.env` key/value settings without overriding variables already exported by the shell, and emits OpenResty environment, resolver, and TLS trust directives. |
| `src/engine/cli/repl.lua` | Opens a line-oriented Lua prompt with the loaded app, configured database module, and discoverable feature/example models. |
| `src/engine/core/errors.lua` | Builds tracebacks, logs unexpected failures, gives development responses a plain-language explanation and next step, and hides internals in production. |
| `src/engine/cli/generators/feature_files.lua` | Generates feature model, controller, request test, and create-table migration files; also copies auth templates. |
| `src/engine/storage/data_files.lua` | Publishes factory and seeder scaffolds and loads their Lua functions. |
| `src/engine/database/seeding/factory.lua` | Loads model defaults, applies attribute overrides, and creates records through the model. |
| `src/engine/database/seeding/seeder.lua` | Generates and runs seed functions against the configured application database. |
| `scripts/lua_path.sh` | Adds the user LuaRocks tree and common Homebrew OpenResty module paths for CLI shell commands. |
| `src/engine/database/migrations/migration_files.lua` | Validates migration directories and filenames, discovers migrations, and atomically generates numbered migration files. |
| `src/engine/database/migrations/migrations.lua` | Applies or rolls back migrations, locks migration runs, and reads migration history for development startup warnings. |
| `src/engine/database/drivers/mysql.lua` | Connects through `resty.mysql` in OpenResty and LuaSQL in CLI commands, with MySQL parameter encoding and test database helpers. |
| `src/engine/database/orm/model.lua` | Defines typed model fields, record methods, create/find/update/delete operations, and relationship registration. |
| `scripts/new_app.sh` | Creates a standalone app directory and copies the matching CLI and engine release. |
| `src/engine/runtime/openresty.lua` | Reads HTTP JSON bodies, serializes response tables, writes status and headers, and returns the response. |
| `src/engine/core/project.lua` | Loads the application entry point and registers matching model and policy files in `src/`. |
| `src/engine/core/path.lua` | Compiles path patterns and inserts or matches dynamic path segments in a route trie. |
| `src/engine/database/query.lua` | Builds parameterized query objects for filters, projections, ordering, limits, eager loads, pagination, count, and existence checks. |
| `src/engine/database/orm/relations.lua` | Registers `belongs_to` and `has_many` relationships, batches eager loads, and errors when an unloaded parent is read. |
| `src/engine/http/rejection.lua` | Represents expected HTTP failures such as validation, not found, or forbidden without treating them as server errors. |
| `src/engine/http/router.lua` | Collects controller routes and provides middleware that binds route parameters to model records. |
| `scripts/run_tests.sh` | Creates a disposable test database and executes each `src/tests/*.lua` file in a new app. |
| `src/engine/database/schema.lua` | Migration schema DSL for tables, columns, defaults, references, and indexes. |
| `config/openresty/serve.conf` | OpenResty configuration: worker settings, thread pool, Lua paths, shared sign-in limiter, and HTTP entry point. |
| `scripts/serve.sh` | Sets runtime paths and database user, creates temporary OpenResty runtime files, starts the server, optionally watches Lua/config files and restarts it, then cleans up. |
| `scripts/dev.sh` | Runs the watch server and configured queue workers together, and stops and reaps all children on shutdown or failure. |
| `src/engine/auth/sign_in_limit.lua` | Limits token sign-in attempts per client IP, using OpenResty's shared dictionary for live HTTP. |
| `src/engine/database/drivers/sqlite.lua` | SQLite FFI adapter for prepared statements, typed values, transactions, busy timeout, and one idle connection per worker. |
| `src/engine/database/drivers/sqlite_token.lua` | Creates opaque tokens and hashes them for SQLite and MySQL using versioned OpenSSL crypto on macOS. |
| `src/engine/testing/test.lua` | Loads the current app by default and provides an in-process request client with bearer support. |
| `src/engine/testing/test_fakes.lua` | Captures outgoing mail and queued jobs, and provides in-memory versions of local storage disks. |
| `src/engine/testing/test_scope.lua` | Installs and restores test doubles for the current coroutine, including nested scopes. |
| `src/engine/cli/upgrade.lua` | Atomically stages and activates a new engine and CLI release in a generated app. |
| `scripts/upgrade.sh` | Resolves the target app and launches the upgrade process. |
| `src/engine/validation/validation.lua` | Creates reusable request definitions and validates JSON fields for inline or shared rules. |

### Generated authentication templates

Files under `resources/templates/auth/` are copied into an application by `luxid gen auth`:

| File | Generated content |
| --- | --- |
| `controller.lua` | Sign-in, current-user password change, and token revocation routes. |
| `migration.lua` | Users, credentials, and API token tables. |
| `model.lua` | User model declaration. |
| `test.lua` | Request test for sign-in, `/me`, token revocation, and authentication failure. |

## 3. Application assembly and startup

An application begins with `App.new()`. Controllers build their routers locally and return them through `route()`. `app:mount(prefix, router)` combines the prefix and route paths, compiles path segments, rejects duplicate routes, and inserts routes into method-specific indexes. Exact paths use direct table lookup; dynamic paths use a segment trie.

```lua
local App = require("engine.core.app")
local app = App.new({
    database = {
        driver = "sqlite",
        path = "storage/development.sqlite3",
    },
})

app:mount("/", require("src.controllers.auth").route())
app:mount("/todos", require("src.controllers.todos").route())

return app
```

Running `luxid dev` follows this sequence:

1. `luxid dev` validates the port, reads app-root `.env` without overriding shell-exported values, and launches `scripts/serve.sh` directly or through the worker supervisor.
2. `serve.sh` sources `lua_path.sh`, sets `PGUSER` if it is unset, makes a temporary OpenResty prefix, and links the app root as `source`.
3. `serve.conf` starts OpenResty, passes `.env` variable names through Nginx `env` directives, and adds the app root and active framework release to `lua_package_path`.
4. `init_by_lua_block` loads `src/application.lua` and `engine.runtime.openresty` once when the worker initializes.
5. Controller modules and their route tables are loaded and mounted before requests arrive.
6. The first worker schedules a read of the migration history in development and prints `luxid migrate` if migrations are pending.

`serve.sh` computes a checksum of Lua and OpenResty config files every half second. A change stops and starts the local OpenResty process so app modules are loaded again. The watcher skips `.git`, `.luxid`, and `storage` directories.

The global CLI delegates app commands to `.luxid/current/bin/luxid`. Upgrades switch the active release inside `.luxid/`. Luxid resolves older, flat `engine.*` imports when it loads an existing app.

## 4. HTTP request lifecycle

```mermaid
sequenceDiagram
    participant C as Client
    participant N as OpenResty
    participant O as engine.runtime.openresty
    participant A as engine.core.app
    participant R as Router index
    participant H as Middleware / handler
    participant D as engine.database.database

    C->>N: HTTP request
    N->>O: serve(application)
    O->>A: dispatch(method, path, request)
    A->>R: exact lookup, then dynamic trie lookup
    R-->>A: matched handlers and path parameters
    A->>A: create a fresh context
    loop Handlers in declared order
        A->>H: handler(context)
        opt Handler accesses a model
            H->>D: query or transaction
            D-->>H: rows or error
        end
        H-->>A: response or nil to continue
    end
    A-->>O: response table
    O->>O: encode JSON, set status and headers
    O-->>C: HTTP response
```

The request path in more detail:

1. OpenResty accepts the request and invokes `engine.openresty.serve`.
2. `engine.runtime.openresty` captures the method, normalized URI, authorization header, and lazy readers for query arguments and JSON bodies.
3. `App:dispatch` finds an exact route or walks the dynamic trie. If no method matches, it returns 404 or 405 without calling a controller.
4. Luxid creates a new context with request-local `params`, lazy `query`, policies, and the HTTP request wrapper. Contexts are never shared between requests.
5. The router's handler list runs in order. `auth.required` sets `context.user` and returns `nil` on success. A returned response stops the chain. For example, an unauthorized request returns 401 before the action reads JSON.
6. The action can call `context:validate`, `context:authorize`, a model, and `context:json` or `context:no_content`.
7. Expected rejections such as validation errors are returned with their intended status. Unexpected errors are logged with a traceback. Development responses include the original detail, a likely cause, and a next step; production responses contain only `{"error":"Internal server error"}`.
8. The response goes back to OpenResty. The adapter encodes JSON, sets status and headers, and writes the body.

The request body is read only when validation asks for it. Query parameters are parsed only when the controller reads `context.query`. This keeps unused request data out of handlers that do not need it.

## 5. Controllers, middleware, context, and responses

`engine.http.router` stores the method, local path, and ordered handler functions. It does not execute handlers. `engine.core.app` mounts and indexes those routes and performs dispatch.

Middleware and actions use the same contract:

```lua
function handler(context)
    if should_stop(context) then
        return context:json({ error = "Not allowed" }, 403)
    end
end
```

Returning `nil` means “continue.” Returning a response ends dispatch. A context response is a Lua table such as `{ status = 201, body = value }`. `context:json_array` marks array output explicitly so an empty list serializes as `[]`. `context:json_page` serializes `{data, next_cursor}` and emits an explicit JSON `null` cursor when there is no next page.

The context is currently created in `src/engine/core/app.lua`. It exposes:

| API | Behavior |
| --- | --- |
| `context.params` | Dynamic route parameters, such as `context.params.id`. |
| `context.query` | Lazily parsed query argument table. |
| `context.user` | Set by successful authentication middleware. |
| `context:validate(rules, options)` | Reads JSON once and returns validated fields or rejects with 400, 415, or 422. |
| `context:authorize(action, record)` | Applies the registered policy for the record's model or rejects with 403. |
| `context:upload(name, options)` | Reads a named multipart file and enforces an optional per-file byte limit. |
| `context:download(data, filename)` | Returns a binary attachment with a server chosen download name. |
| `context:json(body, status)` | JSON response, default status 200. |
| `context:json_array(items, status)` | JSON array response, including the empty array case. |
| `context:json_page(page, items)` | Cursor page response. |
| `context:no_content()` | 204 response with no body. |

## 6. Active Record and query flow

`engine.database.orm.model` maps a model name to a conventional table name. `Model.define("Todo", fields)` maps to the `todos` table. Field declarations define the supported values. Each loaded row becomes a record whose metatable exposes model methods and relationships.

`engine.database.query` holds immutable query refinements and compiles SQL with bound values. Callers can chain filters and ordering, then execute with `all`, `first`, `exists`, `count`, or `paginate`.

```lua
local page = Todo:where("user_id", context.user.id)
    :where("completed", false)
    :order_by("id", "desc")
    :paginate({ after = context.query.after, per_page = 20 })
```

`engine.database.orm.relations` provides `belongs_to` and `has_many`. Parent relationships must be explicitly loaded with `:with("author")`; eager loading fetches related rows in one batch. Reading a parent relationship that was not loaded raises an error instead of quietly issuing another query.

`engine.database.orm.model` also provides `with_locked(id, fn)`. It wraps record lookup and work in a transaction and appends `FOR UPDATE` on PostgreSQL and MySQL. SQLite omits the row lock because `BEGIN IMMEDIATE` serializes writers.

## 7. Database and transaction flow

`engine.database.database` selects its adapter when `App.new({ database = ... })` configures the application:

- Generated applications call `App.new({ database = { driver = "sqlite", path = "storage/development.sqlite3" } })`, so they need no separately installed database server.
- `LUXID_DATABASE` can select `sqlite`, `postgres`, or `mysql` for a process. A non-empty `LUXID_SQLITE_PATH` also selects SQLite and overrides the configured file path unless `LUXID_DATABASE` is set explicitly.
- PostgreSQL uses `PGDATABASE`, `PGHOST`, `PGPORT`, `PGUSER`, and optional `PGPASSWORD`. Its defaults are `luxid_dev`, `127.0.0.1`, `5432`, and the current OS user.
- MySQL uses `MYSQLDATABASE`, `MYSQLHOST`, `MYSQLPORT`, `MYSQLUSER`, and optional `MYSQLPASSWORD`. Command-line database operations use LuaSQL; OpenResty requests use its nonblocking `resty.mysql` driver.

For PostgreSQL, a query opens a pgmoon connection. For MySQL, Luxid uses `resty.mysql` in OpenResty and LuaSQL for command-line operations; MySQL SQL parameters are encoded as hex literals before execution. Under OpenResty, connections are returned to the worker's keepalive pool. MySQL `drop_index` calls include the table name, and dropping a foreign-key column passes `{ references = true }` to `drop_column`. SQLite uses an FFI adapter with prepared statements, a five-second busy timeout, foreign keys enabled on each connection, and one cached idle connection per worker.

`Database.transaction(fn)` pins operations in the current Lua coroutine to one connection. It commits when the callback returns and rolls back on error. Nested transactions are currently rejected. MySQL DDL can implicitly commit, so a migration that contains multiple schema changes may leave earlier changes applied if a later change fails. MySQL migration runs use a named server lock to prevent concurrent migration processes.

## 8. Migrations

Migration files are Lua modules named `YYYYMMDD_NNN_description.lua`. Each returns `up(schema)` and `down(schema)`. `engine.database.migrations.migration_files` validates, discovers, and generates migration modules. `engine.database.schema` supplies table, column, reference, default, and index builders. `engine.database.migrations.migrations` applies migrations in filename order inside a transaction and stores the applied names in `luxid_migrations`.

New apps set `app.migrations_dir` to `src/migrations`. The root example points to `examples/issues/migrations`. `luxid migrate` applies pending migrations; `luxid migrate rollback` reverts the last one. PostgreSQL migration runs acquire an advisory transaction lock so two deploy processes do not apply the same migration concurrently.

## 9. Authentication and authorization

The generated auth feature owns its routes and migration. It stores users, Argon2id password hashes, and opaque bearer tokens. The raw token is returned once; the database stores a digest. Tokens expire after 30 days. Authentication queries the digest and expiry before setting `context.user`.

Password hashing uses libsodium. In OpenResty, `engine.auth.auth` sends password work to the configured `luxid_passwords` thread pool instead of blocking the request worker. The token sign-in route includes a per-IP limiter: OpenResty uses `lua_shared_dict` to share counts between workers; the in-process test client uses a local table.

When the application loads, Luxid pairs `src/policies/<name>.lua` with `src/models/<name>.lua`. An explicit `app:policy(model, rules)` registration takes precedence. During a request, `context:authorize("edit", record)` reads the model from the record and looks up its registered policy. Missing rules and rules that do not return exactly `true` reject with 403.

## 10. CLI and app lifecycle

`luxid gen <thing>` generates files. Common operations use top-level commands such as `luxid dev` and `luxid migrate`, while related actions are grouped under names such as `luxid jobs`. The CLI loads `src/application.lua` for commands that need the app.

| Command | Effect |
| --- | --- |
| `luxid new NAME` | Creates a standalone app with a bundled engine and CLI, then prints setup commands. |
| `luxid gen controller PLURAL` | Generates a model, controller, request test, and create migration, then mounts the controller at `/PLURAL`. |
| `luxid gen auth` | Generates the user/auth files and migration, then mounts the auth controller at `/`. |
| `luxid gen job NAME` | Creates `src/jobs/NAME.lua` and adds the queue migration once when the app uses a migrations directory. Workers load the handler from the matching file. |
| `luxid gen queue-migration` | Generates the migration for the queue table. |
| `luxid gen schedule` | Prepares the schedule file and migrations without applying them. |
| `luxid schedule run` | Queues the jobs due in the current scheduling pass. |
| `luxid routes` | Lists mounted routes without connecting to the database. |
| `luxid doctor` | Checks the application config, OpenResty, Lua modules, and database connectivity. |
| `luxid repl` | Loads the app and models into an interactive Lua prompt for local inspection. |
| `luxid migrate` | Applies pending migrations. |
| `luxid test` | Migrates a disposable database and runs the app's request tests. |
| `luxid gen request NAME` | Creates a reusable validation definition under `src/requests/`. |
| `luxid gen factory TABLE` | Creates a factory in `src/factories/` named after the model's table. |
| `luxid gen seeder NAME` | Creates a seeder in `src/seeders/`. |
| `luxid seed [NAME]` | Runs the named seeder, defaulting to `database`. |
| `luxid dev [--port PORT]` | Starts the watch server and one worker per queue listed in `App.new({ dev = { queues = ... } })`. |
| `luxid user create` | Provisions an account from terminal input. |
| `luxid upgrade APP` | Stages an engine release and switches the app's active release link. |

`luxid test` discovers `src/tests/*.lua`. `Test.client()` loads the current app in the test process. A test can pass its own app with `Test.client(app)`. In this source checkout, engine tests are kept under `tests/` and are run using the commands in [README.md](../README.md).

## 11. Implemented boundaries

Luxid serves JSON APIs with authentication, authorization, validation, migrations, PostgreSQL/MySQL/SQLite access, controller generation, caching, SMTP email, and database backed jobs. The cache is shared across OpenResty workers on one server instance. Standalone workers can send SMTP mail through libcurl. An external timer such as cron invokes the scheduler, and the job workers process the resulting jobs.

For the hands-on app workflow, continue with [TUTORIAL.md](TUTORIAL.md). For existing endpoints and commands, see [README.md](../README.md).
