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

If you have not created the database schema yet, leave the prompt with `exit`, run `luxid migrate`, then start the REPL again. Check the active settings first if the app may point at a shared or production database.

## Values available at the prompt

| Name | What it contains |
| --- | --- |
| `app` | The application table returned by `src/application.lua`, including its registered routes, policies, migration settings, and methods. |
| `db` | The configured `engine.database.database` module. Use it for raw queries, transactions, and database settings. |
| `models` | Model modules discovered under `src/models/*.lua`, keyed by filename. Legacy apps and the engine checkout use their original discovery paths. |
| `require` | Lua's normal `require` function, so you can load other app or engine modules. |
| Standard globals | Lua standard libraries and globals are available through the normal Lua environment, including `print`, `pairs`, `ipairs`, `string`, `table`, `math`, `os`, `io`, and `debug`. |

For example, `src/models/issues.lua` is available as `models.issues`. A model that fails to load is reported on stderr and omitted from `models`.

## Enter Lua

Enter one statement or expression per line. When a line is an expression, Luxid displays its returned value:

```lua
luxid> 1 + 2
3
luxid> models.issues:count()
42
luxid> models.issues:find(1)
{
  author_id = 2,
  description = "A sample issue",
  id = 1,
  status = "open",
  title = "A sample issue"
}
```

Use `print(...)` when you want output from a statement or want to format a result yourself. Assignments at the top level persist between input lines:

```lua
luxid> issue = models.issues:find(1)
luxid> issue.title
"A sample issue"
```

`local` variables belong to one input line and do not persist. The prompt does not currently support a multiline editor; put a complete expression or statement on one line. Use `do ... end` on one line for a short block.

Syntax errors and runtime errors are printed at the prompt and do not close the session. Use `help` for the short built-in command summary. Type `exit`, `quit`, or press Ctrl-D to leave.

## Inspect records with models

The model interface uses Luxid's Active Record API. Queries are lazy until a terminal operation such as `all`, `first`, `count`, or `exists` runs them.

```lua
models.issues:all()
models.issues:find(1)
models.issues:where("status", "open"):all()
models.issues:where("author_id", 2):order_by("id", "desc"):limit(10):all()
models.issues:count()
models.issues:where("status", "closed"):exists()
models.issues:where("status", "open"):first()
```

Supported query operations include:

- `:where(field, value)` for equality, or `:where(field, operator, value)` using `=`, `<>`, `!=`, `<`, `<=`, `>`, or `>=`.
- `:order_by(field)` or `:order_by(field, "asc")` / `:order_by(field, "desc")`.
- `:limit(number)` with a non-negative whole number.
- `:select(field, ...)` to fetch only selected model fields.
- `:with(relation)` to eager-load a declared `belongs_to` relation. Include its foreign-key field when using `:select`.
- `:all()`, `:first()`, `:exists()`, and `:count()` to execute the query.
- `:paginate({ per_page = 20, after = cursor })` for cursor pagination.

Use `db.NULL` or `require("engine.database.orm.model").NULL` to filter for SQL `NULL`:

```lua
models.issues:where("author_id", "=", db.NULL):all()
```

An unknown model key usually means the file is outside `src/models/` or failed to load. You can also load a module directly with `require("src.models.issues")`.

## Create, update, and delete records

The REPL allows writes. Use the same model methods as application code:

```lua
issue = models.issues:create({ title = "Check the import", status = "open" })
issue:update({ status = "closed" })
issue:delete()
```

Model writes validate declared fields and their Lua types. The database may enforce additional required fields, foreign keys, and unique constraints. For nullable fields, use `db.NULL` to write SQL `NULL` when needed. Do not use these examples against production unless you intentionally want to change production data.

## Run SQL directly

`db.query(sql, ...)` executes one SQL statement and binds values using `$1`, `$2`, and so on. Results are returned as a Lua table of rows:

```lua
db.query("SELECT id, title, status FROM issues ORDER BY id DESC LIMIT $1", 10)
db.query("SELECT COUNT(*) AS total FROM issues")
db.query("SELECT id, title FROM issues WHERE status = $1", "open")
```

For PostgreSQL and SQLite, a query can use the SQL supported by that database. MySQL values are encoded by Luxid's MySQL adapter. Keep identifiers such as table and column names in the SQL text; bind parameters are for values, not SQL identifiers. Each call normally obtains a connection for the query and returns its result.

The `db.transaction(function(execute) ... end)` callback runs its statements in a transaction. The callback receives `execute(sql, ...)`, which uses the transaction's connection:

```lua
db.transaction(function(execute)
    execute("UPDATE issues SET status = $1 WHERE id = $2", "closed", 1)
    execute("UPDATE issues SET title = $1 WHERE id = $2", "Closed issue", 1)
end)
```

If the callback errors, Luxid rolls the transaction back and reports the error at the prompt. Nested transactions are not supported.

## Work with the application and modules

Because `app` is the actual loaded application, you can inspect its routes:

```lua
app:routes()
```

You can load any module discoverable through the app's Lua module path:

```lua
auth = require("engine.auth.auth")
auth.prune()
```

Module functions may have their own requirements, such as authentication context, available database tables, or runtime-only OpenResty APIs. If a module expects `ngx`, it may not work in the standalone REPL.

## How values are displayed

Luxid formats returned Lua tables as readable, indented key/value output. It limits table expansion to four nested levels and fifty entries per table; deeper or larger values are abbreviated. Strings are quoted. `nil`, booleans, and numbers use Lua's normal text form. Use `print` or inspect a smaller query result when the abbreviated output needs more context.

The REPL evaluates each input line independently. It does not provide command history, tab completion, multiline editing, automatic transaction wrapping, or a database write confirmation prompt. A database write happens when its model method or SQL statement is executed.

## Common problems

| Problem | What it means / what to do |
| --- | --- |
| `src/application.lua` cannot load | Fix its Lua error or missing module first. Run `luxid doctor` for runtime and database checks. |
| `models` is empty | Add model files under `src/models/`, or load a model with `require`. |
| A model load warning appears | The named model module raised an error while loading. Read that error; check its imports, model definition, and database configuration. |
| `no such table` / `relation ... does not exist` | The selected database is missing a table. Run `luxid migrate` against the intended database. |
| `connection refused` or authentication failure | Check `.env`, exported shell variables, and whether the configured database server is running and accepts those credentials. |
| `unknown query column` | The field is not declared in that model. Check its model definition and spelling. |
| `no such column` | The model/query expects a column absent from the database. Update and run the appropriate migration. |

See [ERRORS.md](ERRORS.md) for the wider list of Luxid errors and suggested fixes.
