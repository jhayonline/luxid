# Navigating the Luxid repository

Start with [`src/application.lua`](../src/application.lua) to see what this checkout runs. It loads the bundled Issues API. Open [`examples/issues/application.lua`](../examples/issues/application.lua) to see its route prefixes, policy registration, and migration directory. For framework behavior shared by every app, look in [`src/engine/`](../src/engine/).

## Directory map

| Location | What you’ll find |
| --- | --- |
| [`src/engine/`](../src/engine/) | The Lua framework. Modules are grouped by responsibility, including HTTP, database, auth, and jobs. |
| [`bin/luxid`](../bin/luxid) | The CLI entry point. Start here to see how a command is parsed and which module or script handles it. |
| [`scripts/`](../scripts/) and [`config/openresty/`](../config/openresty/) | App scaffolding, local server startup and reload, test setup, upgrades, and OpenResty configuration. |
| [`resources/templates/auth/`](../resources/templates/auth/) | The model, controller, migration, and test copied into an app by `luxid gen auth`. |
| [`examples/`](../examples/) | The Issues API, its migrations and policy, the token controller, and the user model. |
| [`tests/`](../tests/) | Focused checks under `unit/`, checks across engine components under `integration/`, and CLI and HTTP workflows under `e2e/`. |
| [`benchmarks/`](../benchmarks/) | In-process measurements under `micro/`, database workloads under `workloads/`, and HTTP measurement and release verification under `release/`. |
| [`docs/`](./) | The architecture guide, CLI reference, tutorials, and other project documentation. |

In an app created with `luxid new`, look under its `src/` for application files such as `controllers/`, `models/`, `migrations/`, and `tests/`. The generated app’s active copy of the framework lives under `.luxid/current/`. When editing Luxid itself, use the source checkout’s `src/engine/`.

## Follow one request

Use `GET /issues/1` to follow an actual route through the code.

1. [`examples/issues/application.lua`](../examples/issues/application.lua) mounts `Issues.route()` at `/issues`. Run `./bin/luxid routes` from the checkout root to see the mounted paths.
2. [`config/openresty/serve.conf`](../config/openresty/serve.conf) passes HTTP requests to [`OpenResty.serve`](../src/engine/runtime/openresty.lua). That module adapts the incoming request for the app and writes the outgoing response.
3. [`App:dispatch`](../src/engine/core/app.lua) matches the method and path, creates the request’s `context`, and runs the route’s handlers. [`core/path.lua`](../src/engine/core/path.lua) handles matching dynamic segments such as `:id`.
4. [`examples/issues/controller.lua`](../examples/issues/controller.lua) declares `GET /:id` in `Issues.route()`. Its `Issues.show` handler reads `context.params.id`, calls `Issue:find`, and returns JSON.
5. [`examples/issues/model.lua`](../examples/issues/model.lua) defines the Issue model. Follow [the ORM](../src/engine/database/orm/model.lua) and [the database module](../src/engine/database/database.lua) to see how a model lookup reaches the configured database.

Lua imports translate directly to file paths. For example, `require("engine.http.router")` loads [`src/engine/http/router.lua`](../src/engine/http/router.lua). Replace dots with slashes, then look under `src/`.

## Where to start for a change

| If you’re working on… | Open these first |
| --- | --- |
| Routes, middleware, or request context | [Router declarations](../src/engine/http/router.lua), [dispatch and context](../src/engine/core/app.lua), and [CORS and rate limiting](../src/engine/http/middleware/). |
| Request validation or HTTP errors | [Validation rules](../src/engine/validation/validation.lua), [expected HTTP rejections](../src/engine/http/rejection.lua), and [unexpected error handling](../src/engine/core/errors.lua). |
| Database queries or models | [Query builder](../src/engine/database/query.lua), [ORM and relationships](../src/engine/database/orm/), and [database connection and transaction handling](../src/engine/database/database.lua). |
| Migrations or seed data | [Migration discovery and execution](../src/engine/database/migrations/), [schema operations](../src/engine/database/schema.lua), and [factories and seeders](../src/engine/database/seeding/). |
| Login, bearer tokens, or policies | [Auth engine](../src/engine/auth/), [generated auth controller](../resources/templates/auth/controller.lua), and [example policy](../examples/issues/policy.lua). |
| CLI commands and generated files | [Command dispatch](../bin/luxid), [controller generator](../src/engine/cli/generators/feature_files.lua), and [new-app scaffold](../scripts/new_app.sh). |
| Local startup or configuration | [Environment loader](../src/engine/core/env.lua), [application loader](../src/engine/core/project.lua), and [server startup and reload](../scripts/serve.sh). |
| Jobs, email, or schedules | [Queue and worker](../src/engine/queue/), [mail transports](../src/engine/mail/), and [scheduling](../src/engine/scheduling/). |
| Cache, uploads, or file storage | [Cache](../src/engine/cache/cache.lua) and [upload parsing and storage](../src/engine/storage/). |
| Test client or test doubles | [Testing helpers](../src/engine/testing/) and [the test runner](../scripts/run_tests.sh). |

## Find the closest test

From the checkout root, these commands list routes and run the in-process routing checks:

```sh
./bin/luxid routes
. scripts/lua_path.sh
luajit tests/integration/dispatch.lua
```

- For field types, relationships, or sign-in limits, start with [`tests/unit/`](../tests/unit/).
- For request dispatch and PostgreSQL persistence, start with [`tests/integration/`](../tests/integration/).
- For app generation, auth generation, or upgrades, run `sh tests/e2e/generated-backend.sh`. It uses a temporary SQLite app.
- For development startup, run `sh tests/e2e/serve.sh`. It starts OpenResty for a temporary app and checks the pending-migration message and the generated endpoint.

## Keep reading

- [Architecture](ARCHITECTURE.md) covers the request lifecycle and individual engine files in more depth.
- [CLI reference](LUXIDCOMMAND.md) explains command syntax and what each command does.
- [Todo tutorial](TUTORIAL.md) walks through writing an app step by step.
- [Error reference](ERRORS.md) helps diagnose problems while running an app.
