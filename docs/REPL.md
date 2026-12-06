# Using the Luxid REPL

`luxid repl` starts an interactive Lua session from a Luxid application directory. It loads the app configuration and gives you a quick way to inspect local data, try model queries, and run database statements without creating a temporary controller or script.

The REPL runs ordinary Lua with access to the app's modules and standard Lua globals. It is not a sandbox. It can change database records and can access files and operating-system functions available to Lua. Use it only with an application and database you trust.

## Start the REPL

From the app root containing `src/`:

```sh
luxid repl
```

Luxid reads `.env` using the same rules as other app commands, then loads `src/application.lua` and connects through the database configured by the app. Exported shell variables take precedence over values in `.env`.

The prompt prints the selected database driver and each model it discovers, for example:

```text
Loaded model: models.issues
Luxid REPL (sqlite). Type help for examples; Ctrl-D or exit to leave.
luxid>
```
