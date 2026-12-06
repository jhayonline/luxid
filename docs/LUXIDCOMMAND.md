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
