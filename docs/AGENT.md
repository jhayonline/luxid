# Coding agents in Luxid

A new Luxid app includes `AGENTS.md` at its root. It tells agents where code belongs, how controllers and middleware work, and which commands verify a change. Keep app-specific conventions in that file.

For an existing app, upgrade its bundled Luxid release, then run:

```sh
luxid agent install
luxid agent docs
luxid agent docs routing
```

The installer leaves an existing `AGENTS.md` intact. The guides live in the bundled release, so agents get examples for the Luxid version the app actually runs.

## Connect an MCP client

Configure the client to start this command over stdio. Use an absolute path to the application so Luxid can find the app's bundled release from any working directory.

```sh
luxid agent mcp /absolute/path/to/todo-api
```

For a client that accepts an `mcpServers` JSON object, the configuration looks like this:

```json
{
  "mcpServers": {
    "luxid": {
      "command": "/absolute/path/to/bin/luxid",
      "args": ["agent", "mcp", "/absolute/path/to/todo-api"]
    }
  }
}
```

Use the absolute path to your installed Luxid executable for `command`. The MCP server is started by the client as a local subprocess. A running `luxid dev` server is optional.

| Tool | What it returns |
| --- | --- |
| `project_info` | The active Luxid version, app entry point, environment, and database driver |
| `list_routes` | Mounted HTTP methods and paths |
| `list_migrations` | Migration modules in order |
| `database_schema` | Table and column metadata from an existing development SQLite database, optionally filtered by exact table name |
| `search_docs` | Bundled reference topics matching a short keyword query |
| `read_docs` | A reference guide by topic, or the list of topics |

For example, an agent adding a Todo endpoint can check `list_routes`, read the `routing` guide, and inspect the Todo table before editing the controller. The agent can then verify its changes with `luxid test`.

App inspection loads the application's Lua entry point on every call, so route and migration changes show up without reconnecting. Connect MCP only to projects you trust. The tools expose metadata and bundled guides. Database inspection uses a read-only SQLite connection and leaves a missing database untouched. Migration status and live PostgreSQL or MySQL schema inspection are outside this first release.
