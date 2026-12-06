# Luxid CLI command reference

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

Creates a new application directory with a bundled engine, a starter `src/application.lua`, `.env`, `.env.example`, and the source and storage directories. The default SQLite database path is `storage/development.sqlite3`. Pick a directory name such as `todo-api` or `tracker`. Luxid rejects an existing destination.

```sh
luxid new todo-api
```
