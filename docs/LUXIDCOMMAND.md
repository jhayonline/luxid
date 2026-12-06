# Luxid CLI command reference

Interactive output uses color to mark results, commands, and errors. Set `NO_COLOR=1` to turn color off. Redirected output is plain text.

Use `luxid gen <thing>` to generate files, `luxid <action>` for everyday operations, and `luxid <group> <action>` for related operations such as jobs and accounts.

Run application commands from the directory containing `.env` and `src/`. Run `luxid new` from the directory where you keep projects. Luxid uses the app's bundled CLI when you run an app command from its root. Exported shell variables take precedence over values in `.env`.

In command syntax, `<name>` means a required argument and `[name]` means an optional argument. Replace the placeholders with actual values.

## A first run

```sh
luxid new todo-api
cd todo-api
luxid doctor
luxid gen controller todos
luxid migrate
luxid test
luxid dev
```

This creates a SQLite app with a `GET /todos` endpoint. The generated table starts with an ID column. Visit `http://127.0.0.1:8080/todos` to see its empty list, then follow the [Todo tutorial](TUTORIAL.md) to add fields, authentication, and more routes.

## Help and version

### `luxid --help`

Prints the command list and accepted arguments. Running `luxid` with no arguments prints the same list.

### `luxid --version`

Prints the active Luxid release. From an app root, it reports the bundled version used by that app. From outside an app, it reports the version of the CLI you invoked.

## Projects and local development

### `luxid new <name>`

Creates a new application directory with a bundled engine, a project `README.md`, a starter `src/application.lua`, `.env`, `.env.example`, and the source and storage directories. The README walks you through generating a controller and making your first request. The default SQLite database path is `storage/development.sqlite3`. Pick a directory name such as `todo-api` or `tracker`. Luxid rejects an existing destination.

```sh
luxid new todo-api
```

### `luxid dev [--port <port>]`

Starts the local OpenResty server with hot reload at `http://127.0.0.1:8080`. Use `--port` with an integer from 1 to 65535 to choose a different port. The command requires an app in the development environment and OpenResty on your PATH.

```sh
luxid dev --port 8081
```

If `App.new` has `dev = { queues = { "default", "mail" } }`, Luxid starts one worker per listed queue. Ctrl-C stops the server and its workers. Lua changes reload the HTTP server. Restart the command after changing a job handler so its worker loads the new code. If migrations are pending, startup tells you to run `luxid migrate`. Apply the queue migration before starting configured workers.

### `luxid test`

Runs the app's request tests in `src/tests/*.lua`. When test files exist, Luxid creates a disposable database, applies the app's migrations there, runs each test file in a separate LuaJIT process, and cleans up the database afterward. `Test.client()` can load the app for you. PostgreSQL and MySQL test accounts need permission to create and drop databases.

### `luxid routes`

Lists mounted HTTP methods and full paths. Run it after generating a controller or changing a mount to see the exact URL a client should call. Route patterns such as `/todos/:id` appear with their parameter names. The command does not need a database connection for ordinary route declarations.

### `luxid doctor`

Checks the app configuration, LuaJIT, OpenResty, Lua dependencies, and the selected database. It reports each check separately. With SQLite, a missing database file is reported without creating it. Start here if the app fails to load or a runtime dependency is missing.

### `luxid repl`

Opens an interactive Lua prompt with `app`, `db`, and discovered models under `models`. For example, `models.todos:count()` queries the Todo table. The prompt uses the configured database, and commands can write to it. Type `help` for examples and `exit` to leave. See the [REPL guide](REPL.md) for more.

### `luxid agent`

Run `luxid agent install` to create `AGENTS.md` in an existing project. Run `luxid agent docs` to list the bundled guides or `luxid agent docs routing` to read one. Configure an MCP client to launch `luxid agent mcp [app-directory]` for local app inspection. See the [coding agent guide](AGENT.md).

### `luxid update self`

Checks GitHub for a newer Luxid prerelease and updates the user-local CLI installation. Use `luxid upgrade .` to update the release bundled with an app.

### `luxid upgrade <app-directory>`

Installs the engine and CLI from the Luxid release you're invoking into an existing app. It stages the files under `.luxid/releases/` and switches the active release after checking the staged CLI. Application source and database migrations stay in place. Stop the dev server and workers first, then invoke the updated Luxid CLI.

```sh
/path/to/updated/luxid/bin/luxid upgrade /path/to/todo-api
cd /path/to/todo-api
luxid --version
luxid test
```

Run `luxid migrate` separately if the app has pending migrations.

## File generators

Run generators from the app root. They write source files and migration files. Use `luxid migrate` separately to apply schema changes.

### `luxid gen controller <name>`

Scaffolds a controller, model, request test, and numbered create-table migration. Use a lowercase plural name such as `todos` or `project_tasks`. For `todos`, it creates `src/controllers/todos.lua`, `src/models/todos.lua`, `src/tests/todos.lua`, and a `create_todos` migration in the configured migrations directory.

The generator mounts the controller at `/todos` in `src/application.lua`. Keep the final `return app` on its own line so Luxid can insert the mount. Add the model fields and columns, then run `luxid migrate` and `luxid test`.

```sh
luxid gen controller todos
```

### `luxid gen auth`

Scaffolds bearer-token authentication. It creates the auth model, controller, request test, and a migration for users, credentials, and API tokens. It also mounts the controller so routes such as `POST /tokens` and `GET /me` are available. Run `luxid migrate` before creating users.

### `luxid gen request <name>`

Creates a reusable validation definition in `src/requests/`. For example, `luxid gen request create_todo` creates `src/requests/create_todo.lua`. Define the input fields there and pass the imported module to `context:validate(...)` in the action. Use `{ partial = true }` in a validation definition for PATCH requests where clients may omit fields.

### `luxid gen migration <name>`

Creates the next numbered migration with empty `up(schema)` and `down(schema)` functions in the app's configured migrations directory. Use a lowercase name such as `add_due_date_to_todos`. Define the schema change in `up` and its reversal in `down`, then run `luxid migrate`.

### `luxid gen factory <model-table>`

Creates a factory in `src/factories/`, named after the model's table. For example, `luxid gen factory todos` creates `src/factories/todos.lua`. Fill in the function's default attributes. Use `Todo:factory():make(overrides)` for a table of attributes and `Todo:factory():create(overrides)` to insert a record through the model.

### `luxid gen seeder <name>`

Creates a seed function in `src/seeders/`. For example, `luxid gen seeder demo` creates `src/seeders/demo.lua`. Add the records the seeder should create, then run `luxid seed demo` after applying the schema.

### `luxid gen job <name>`

Creates a job handler in `src/jobs/`. For example, `luxid gen job send_receipt` creates `src/jobs/send_receipt.lua`. Put the job's work in the returned function, which receives the queued payload. The first job generator also creates the queue migration for apps that discover migrations from a directory. Run `luxid migrate` before pushing or processing jobs.

### `luxid gen queue-migration`

Creates the queue migration for an app with job handlers written by hand. It reuses an existing standard queue migration. Use `luxid migrate` to create the table, then `luxid jobs work` to process jobs.

### `luxid gen schedule`

Creates `src/schedule.lua` and the queue and scheduler migrations if needed. An existing schedule file is kept. Add task entries to the file, apply the migrations with `luxid migrate`, then use `luxid schedule run` to enqueue due jobs.

## Database operations

### `luxid migrate`

Applies pending migrations to the database selected by the app's configuration and environment. Luxid applies them in order, records each completed migration, and reports how many it applied. Running it again with no changes reports zero. Use it after editing a new migration or receiving one from another developer.

### `luxid migrate rollback`

Runs the `down(schema)` function of the most recently applied migration and removes that entry from migration history. It handles one migration per invocation. Read the `down` function before rolling back, since dropping tables or columns can delete data.

### `luxid seed [name]`

Runs the seed function in `src/seeders/<name>.lua` against the configured database. Without a name it uses `src/seeders/database.lua`. Apply migrations first. The seed function runs on every invocation, so add duplicate checks when a seeder should be safe to repeat.

```sh
luxid seed
luxid seed demo
```

## Accounts and tokens

### `luxid user create <email> <name>`

Creates a user and password credential through the generated auth tables. Run `luxid gen auth` and `luxid migrate` first on a fresh app. Quote names containing spaces. Luxid prompts for the password without terminal echo, or reads one line from standard input when used in a script. The password is not a command-line argument.

```sh
luxid user create learner@example.test "Todo Learner"
```

### `luxid user reset-password <email>`

Changes the password for an existing account and revokes all its bearer tokens so the user must sign in again. It reads the new password the same way as `luxid user create`.

```sh
luxid user reset-password learner@example.test
```

### `luxid tokens prune`

Deletes expired bearer tokens from the configured database and prints how many it removed. Use it to clean up expired rows after applying the auth migration.

## Jobs and scheduling

### `luxid jobs work [--once] [--queue <name>] [--sleep <seconds>]`

Starts a worker for one queue. The worker finds the Lua handler for each claimed job, runs it, and retries a raised error according to that job's attempt limit.

| Flag | Behavior |
| --- | --- |
| `--queue <name>` | Selects a queue. The default is `default`. |
| `--once` | Processes at most one available job and exits. |
| `--sleep <seconds>` | Sets the delay when a continuous worker finds an empty queue. The range is 0.1 to 60 seconds, and the default is 1 second. |

```sh
luxid jobs work --queue mail
luxid jobs work --queue mail --once
```

Apply the queue migration before running a worker. A continuous worker runs until stopped. A worker that exits before finishing a job can leave it eligible for another attempt when its lease expires, so make handlers safe to run more than once.

With `--once`, check the worker output to see whether the job completed, will retry, or failed permanently. The flag controls how many jobs the worker claims in that invocation.

### `luxid jobs failed [--limit <1-100>]`

Lists permanently failed jobs, newest failures first. The output includes the job ID, name, queue, attempt count, and last error. By default it shows up to 20 jobs. Pass a limit from 1 to 100 to change that.

```sh
luxid jobs failed --limit 10
```

### `luxid jobs retry <id>`

Requeues a permanently failed job by its numeric ID and resets its attempt count. Fix the cause reported by `luxid jobs failed` first. The job becomes available on its original queue, where a worker can claim it.

```sh
luxid jobs retry 42
```

### `luxid schedule run`

Reads `src/schedule.lua` and queues jobs due in the current pass. Define each task with an `every` interval in seconds or a UTC `daily_at` time. Run this command from cron for recurring passes, and keep workers running for the queues the tasks use. The database records each task's current slot so overlapping scheduler invocations enqueue it only once for that slot.

```sh
luxid gen schedule
luxid migrate
luxid schedule run
```

Configure the schedule file before the first run. The command prints how many jobs it queued. Workers execute those jobs separately.
