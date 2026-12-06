# Using the Luxid REPL

`luxid repl` starts an interactive Lua session from a Luxid application directory. It loads the app configuration and gives you a quick way to inspect local data, try model queries, and run database statements without creating a temporary controller or script.

The REPL runs ordinary Lua with access to the app's modules and standard Lua globals. It is not a sandbox. It can change database records and can access files and operating-system functions available to Lua. Use it only with an application and database you trust.

## Start the REPL

From the app root containing `src/`:

```sh
luxid repl
```
