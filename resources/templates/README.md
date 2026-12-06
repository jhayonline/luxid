
A Lua API powered by Luxid. The starter uses SQLite and reloads the development server when Lua files change.

## Run locally

From the project root, check your setup and generate a Todo controller, model, migration, and request test:

```sh
luxid doctor
luxid gen controller todos
luxid migrate
luxid test
luxid dev
```

In a second terminal, request the endpoint:

```sh
curl http://127.0.0.1:8080/todos
```

You should see `[]`. Open `src/controllers/todos.lua` to find the handler for this request. Use `luxid dev --port 3000` to change the port and Ctrl-C to stop the server.

## Find your way around

| Path | What lives there |
| --- | --- |
| `src/application.lua` | App settings and controller mounts |
| `src/controllers/` | Routes and request handlers |
| `src/models/` and `src/migrations/` | Models and database schema changes |
| `src/requests/` and `src/policies/` | Shared validation rules and authorization policies |
| `src/jobs/` and `src/services/` | Background jobs and application services |
| `src/tests/` | Request tests. `luxid test` uses a separate database. |
| `.env.example` | Local configuration defaults you can share |
| `storage/` | Local files, including `development.sqlite3` |

Keep local settings in `.env` and commit changes to the shared defaults in `.env.example`. For the full command list, run `luxid --help`.

## Working with a coding agent

`AGENTS.md` describes this app's conventions. Run `luxid agent docs` for reference guides shipped with the app's Luxid version. To connect an MCP client, configure it to launch `luxid agent mcp /absolute/path/to/this-app` over stdio.
