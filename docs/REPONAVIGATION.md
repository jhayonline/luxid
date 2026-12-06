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
