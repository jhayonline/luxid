# Luxid Errors

This guide explains the errors Luxid currently creates and the usual way to resolve them. It covers framework and bundled feature messages in this source tree. Lua, OpenResty, the operating system, and database drivers can produce additional wording that depends on their versions; those messages are included where they are common, but no framework can list every possible external error.

In an interactive terminal, CLI errors show a heading, the reason the command failed, and a **Next step** when Luxid can give a specific fix. Errors go to standard error. Set `NO_COLOR=1` to keep the layout without color.

## HTTP responses

| Response | Meaning | What to do |
| --- | --- | --- |
| `400 Invalid or truncated query parameters` | Query parameters could not be read completely. | Check the URL query string for malformed or repeated values and make sure the request is not truncated by a proxy. |
| `400 Expected a JSON object` | The request has no JSON object body, or its first non-space character is not `{`. | Send a JSON object such as `{}` and set `Content-Type: application/json`. |
| `400 Invalid JSON` | The body could not be decoded as JSON. | Check commas, quotes, braces, and escaping; validate the body with a JSON parser. |
| `400 Invalid pagination cursor` | The cursor is malformed or does not match the pagination format. | Pass the `next_cursor` returned by Luxid unchanged, or omit the cursor to start at the first page. |
| `401 Authentication required` | The route requires a valid bearer token. | Sign in, then send `Authorization: Bearer <token>`. |
| `401 Invalid email or password` | Sign-in credentials were not accepted. | Check the email and password. The response intentionally does not say which one was wrong. |
| `401 Invalid current password` | The current password supplied for a password change did not match. | Sign in again and submit the current password for that account. |
| `403 Forbidden` | The policy did not allow the requested action for the current user and record. | Check the matching file under `src/policies/` or the explicit `app:policy` registration, and confirm the rule returns `true` for that user. |
| `CORS origin is not allowed` | The origin on a preflight is absent from the app's allowed origin list. | Add the frontend's exact scheme, hostname, and port to `cors.origins` if it should have browser access. |
| `CORS request header is not allowed` | A preflight requested a header outside `cors.allow_headers`. | Add the intended request header to the list or remove it from the frontend request. |
| `Route not found for CORS preflight` | The requested method has no route at the preflight URL. | Check the frontend URL and method against `luxid routes`. |
| `429 Too many requests` | The request exceeded a rate limit for its key. | Wait for the number of seconds in `Retry-After` before trying again. |
| `Rate limiter temporarily unavailable` | The counter store is missing or ran out of room. | Check that the OpenResty config declares `luxid_rate_limits` and size the dictionary for the traffic it serves. |
| `404 Route not found` | No route matches both the HTTP method and URL path. | Run `luxid routes`; check the controller's `route()` table, mount prefix, spelling, and trailing slash. |
| `404 Issue not found` | The example issue endpoint could not find that record. | Check the issue ID and whether the record exists. Other application features may use their own message. |
| `405 Method not allowed` | The path exists, but not for the method used. | Use one of the methods in the `Allow` response header. |
| `413 Request body too large` | OpenResty stored the request body in a temporary file because it exceeded the in-memory body size. Luxid currently does not read that file. | Reduce the payload or configure the OpenResty request body limit and adapter to support the desired upload size. |
| `415 Expected application/json` | The request body uses a different content type. | Set `Content-Type: application/json`. |
| `422 Validation failed` | One or more input fields did not satisfy the controller's validation rules. | Read the `errors` object; correct the named fields and submit again. A field may say `Required`, `Expected a string`, `Expected a 32-bit integer`, `Expected a boolean`, `Too small`, `Too large`, `Too long`, `Expected valid UTF-8 text without NUL`, or `Field cannot be edited`. |
| `429 Too many sign-in attempts` | The sign-in limit was reached for the client. | Wait for the `Retry-After` duration, then try again. |
| `503 Sign-in temporarily unavailable` | The sign-in limit store could not be updated, so Luxid could not safely determine whether the attempt is allowed. | Check the configured limit store and its connectivity, then retry. |
| `500 Internal server error` | An unexpected error happened while handling a request. | In development, read `message`, `detail`, `hint`, and `traceback` in the response and the matching server log. In production, use the server log; internal details are intentionally hidden. |

Luxid returns `500` for an unexpected handler error and logs the method, path, and traceback. Development is the default. Set `LUXID_ENV=production` to prevent internal diagnostics from appearing in HTTP responses. Expected validation and authorization rejections keep their intended status codes.

## Development error explanations

Development-mode `500` responses keep `error: "Internal server error"` and add:

| Field | Meaning |
| --- | --- |
| `message` | A short explanation of the likely problem. |
| `detail` | The original first-line error from Lua or a dependency. |
| `hint` | A suggested next action. |
| `traceback` | The Lua call stack showing where the failure passed through. |

Luxid recognizes several common database messages:

| Detail commonly seen | Meaning and usual fix |
| --- | --- |
| `no such table`, `relation ... does not exist`, `table ... doesn't exist` | A migration has not created the table or the query uses the wrong table name. Run `luxid migrate` and compare the model's table name with the migration. |
| `no such column`, `unknown column` | The query or model refers to a missing column. Add/fix a migration and run `luxid migrate`; check field and column names. |
| `connection refused`, `could not connect`, `can't connect` | The database server is stopped or the host/port is wrong. Start it and check `PGHOST`/`PGPORT` or `MYSQLHOST`/`MYSQLPORT`. |
| PostgreSQL `role ... does not exist`, `password authentication failed`; MySQL `access denied` | The database rejected the configured user or password. Check `PGUSER`/`PGPASSWORD` or `MYSQLUSER`/`MYSQLPASSWORD`. |
| `database ... does not exist`, `unknown database` | The selected database was not created or its name is incorrect. Check `PGDATABASE` or `MYSQLDATABASE`, and create the database if needed. |
| SQLite `unable to open database file` | The SQLite file's parent directory is missing or inaccessible. Create the directory and check file permissions and `LUXID_SQLITE_PATH`. |

These explanations are best-effort matches against driver text. If a message does not match, the original `detail` and `traceback` remain available in development.

## App setup and configuration errors

| Error text or symptom | Meaning | What to do |
| --- | --- | --- |
| `run this command from the app root containing src/application.lua` | An app command was run outside a Luxid app root. | `cd` into the app root containing `src/` and retry. |
| `src/application.lua must return an app` | The application file returned something other than the app table. | Return the result of `App.new(...)` after registering routes and migrations. |
| `.env:N: expected KEY=value` | A nonblank, non-comment line in `.env` does not use the supported assignment syntax. | Use `NAME=value` with a valid environment variable name; do not prefix it with `export`. |
| `.env:N: unclosed or trailing text after quoted value` | A quoted value is missing its closing quote or has text after it. | Close the value with the same quote and put any comment on a separate line. |
| `.env:N: duplicate environment variable NAME` | The same key appears more than once in `.env`. | Keep one assignment per variable. |
| `.env:N: environment values cannot contain a NUL byte` | The value contains a byte that operating system environment variables cannot represent. | Remove the NUL byte from the value. |
| `could not read .env: ...` | Luxid could not read the app's environment file. | Check that `.env` is a readable regular file and that the app directory permissions allow access. |
| Error while loading `application.lua` | Lua could not parse or execute app configuration, or one of its `require` calls failed. | Read the first Lua error and file/line. Fix that syntax error, missing module, or configuration issue. Run `luxid doctor` for runtime and database checks. |
| `expected database driver sqlite, postgres, or mysql` | The selected database driver value is unsupported. | Set `database.driver` or `LUXID_DATABASE` to `sqlite`, `postgres`, or `mysql`. |
| `expected a SQLite database path` | SQLite was selected without a usable file path. | Set `database.path` in `App.new({ database = ... })` or set `LUXID_SQLITE_PATH`. |
| `expected environment to "development" or "production"` | `LUXID_ENV` or `options.environment` has an unsupported value. | Use `development` or `production`. |
| `expected a route starting with /` / `expected a mount prefix starting with /` | A route path or mount prefix is not an absolute URL path. | Begin it with `/`, for example `router:get("/issues", ...)` and `app:mount("/api", ...)`. |
| `duplicate GET route: ...` (or another method) | Two routes with the same method and path shape were registered. | Remove or rename one route. Dynamic names such as `:id` count as the same shape as `:slug`. |
| `invalid parameter in route: ...` | A dynamic route segment is malformed. | Use a named segment such as `/:id`; avoid empty parameter names and malformed colon segments. |
| `repeated parameter in route: ...` | A dynamic parameter name appears more than once in one route. | Give each path parameter a unique name. |
| `expected at least one handler` / `expected a handler function` | A route was registered without a handler or with a non-function handler. | Pass one or more functions to the route declaration. Middleware may be supplied as a handler function too. |
| `handler returned an invalid response` | A handler returned a value that is not a response table with a numeric `status`. | Return `context:json(...)`, `context:json_array(...)`, `context:json_page(...)`, or `context:no_content()`. |
| `GET /path finished without a response` | Every handler returned `nil` without any handler returning a response. | Ensure middleware either returns a response to stop the chain or calls onward by returning `nil`, and that a later handler returns a response. |
| `load the related model before querying: Author` | A relationship names a model that has not been registered with the relations system. | Require/register the related model before defining or using that relationship. |
| `duplicate model: Issue` | The same model name was registered twice. | Keep one model definition for that model name and require that module consistently. |
| `load the relationship with :with("author")` | Code read a relationship that was not eager-loaded. | Add `:with("author")` to the query before reading `record.author`. |

## Models and queries

| Error text | Meaning | What to do |
| --- | --- | --- |
| `expected a model name such as Issue` | The model name does not follow Luxid's model naming convention. | Use a name starting with an uppercase letter followed by letters or digits. |
| `invalid model field: title` | The model field value is not a field created by `Model.field`. | Define each field with the appropriate constructor, such as `field.string()` or `field.integer()`. |
| `expected an integer id` | A model has no required integer `id` field. | Include `id = field.integer()` in the model definition. |
| `unknown or read-only field: ...` | A create/update payload includes an undeclared field or attempts to set `id`. | Declare the field or remove it from the write payload. IDs are assigned by the database. |
| `required field: ...` | A required model field is missing or nil. | Supply a value, or mark the field optional in its definition if nil is allowed. |
| `expected integer: ...`, `expected boolean: ...`, `expected string: ...` | A value has the wrong Lua type for its model field. | Pass a Lua number with no fractional part, boolean, or string as appropriate. |
| `invalid integer column: ...` | A database row contains a value Luxid cannot convert to an integer. | Check the database column type and stored data; migrate or repair invalid rows. |
| `update requires a loaded record` | `update` was called on a new, projected, or otherwise unloaded record. | Load the record first, or use the model query/update API intended for your operation. |
| `record no longer exists` | A previously loaded record was removed before it could be updated. | Re-fetch the record and handle the missing-record case. |
| `delete requires a loaded record with an id` | `delete` was called on a record without a persisted ID. | Load or create the record before deleting it. |
| `unknown query column: ...` | A filter/order query references a field absent from the model. | Use a declared model field and check its spelling. |
| `select requires at least one field` / `duplicate selected field: ...` | A projection has no fields or repeats a field. | List one or more distinct model fields in `:select(...)`. |
| `select the foreign key for author` | A projection omitted the foreign key needed to hydrate a selected relationship. | Include the relation key, such as `author_id`, in the selected fields. |
| `expected a value or an operator and value` | A filter call has the wrong number of arguments. | Use `:where("status", "open")` or `:where("age", ">", 18)`. |
| `unsupported query operator` / `invalid null comparison` | The filter uses an unsupported operator, or a null comparison other than equality/inequality. | Use a supported comparison operator; use `Model.NULL` with `=` or `<>` to filter nulls. |
| `use Model.NULL to filter for null` | A nil value was passed to a filter, but Lua tables cannot represent a stored nil argument. | Use `Model.NULL` for an explicit SQL `NULL` comparison. |
| `expected a scalar filter value` | A filter value is a table/function or another unsupported type. | Filter using a string, number, boolean, or `Model.NULL`. |
| `expected asc or desc` | An order direction is unsupported. | Use `"asc"` or `"desc"`. |
| `expected a non-negative integer limit` | Limit is negative, fractional, too large, or not numeric. | Supply a whole number from zero through `2147483647`. |
| `expected a belongs_to relationship: ...` | The named relation is not a belongs-to relationship. | Define it as a belongs-to relation or use the correct relation name. |
| `relationship requires a loaded record` | A relationship setter received a value that is not a persisted instance of the expected model. | Load/create the related record first, then assign that model instance. |
| `select id to paginate` | A projection omitted `id`, which cursor pagination requires. | Include `id` or remove the projection. |
| `paginate supplies its own ordering and limit` | A query already has an order or limit that conflicts with cursor pagination. | Remove `:order_by` and `:limit`; pass the page size to `:paginate(size)`. |
| `expected an integer pagination size` | The page size is fractional, zero/negative, or too large. | Pass a positive whole number below `2147483647`. |

## Migrations and schema definitions

| Error text | Meaning | What to do |
| --- | --- | --- |
| `configure app.migrations_dir to generate discoverable migrations` | The app uses an explicit migration list that does not support automatic migration-file generation. | Configure `app.migrations_dir` and use the app's migration directory, or manage the explicit list directly. |
| `expected up or down` | The migration runner received an unsupported direction. | Use the CLI's normal migrate command or rollback command. |
| `migration history differs at ...` | The recorded database migration order no longer matches the migration files. | Restore the missing/renamed migration or reconcile the database's migration history deliberately; do not casually edit migrations already applied to shared databases. |
| `Luxid found ... unapplied migration(s)` | Development startup found migrations that are absent from the database's history. | Run `luxid migrate` from the app root to apply them. |
| `Luxid could not check migration status` | Development startup could not read the database or validate its migration history. | Read the detail after the message and use `luxid doctor` to check the database connection if needed. |
| `could not acquire the MySQL migration lock` | Another process holds the migration lock or the database refused the lock. | Wait for the other migration to finish, check for a stuck migration session, and retry. |
| `expected a migration directory` / `invalid migration directory` | The configured path is missing or contains unsupported path characters. | Set a relative app path such as `migrations` or `examples/issues/migrations`; use letters, numbers, `_`, `-`, and `/`. |
| `cannot read migration directory: ...` | Luxid cannot access the configured migration directory. | Create it and check permissions; ensure the command is run from the app root. |
| `invalid migration filename: ...` / `duplicate migration number: ...` | Migration files do not use unique numeric prefixes in the expected format. | Use a unique 11-digit numeric prefix, underscore, lowercase name, and `.lua`, for example `000000001_add_labels.lua`. |
| `expected a lowercase migration name` | The name passed to `luxid gen migration` is invalid. | Use lowercase letters, digits, and underscores, starting with a letter. |
| `cannot create migration directory`, `cannot stage migration`, `cannot write migration`, `cannot publish migration` | The filesystem operation failed or another process raced to create the same file. | Check directory permissions and free space, then retry; if the migration already exists, choose a new name. |
| `expected cascade` | A foreign-key deletion behavior other than the supported cascade option was requested. | Use `on_delete = "cascade"` or omit the option. |
| `expected a text default` | A schema default is not a supported text value. | Use a string default without a NUL byte. |
| `invalid string length` | A string column length is fractional, below 1, or above 10,485,760. | Use a whole number from 1 through 10,485,760. |
| `invalid binary length` | A binary column length is fractional, below 1, or above 65,535. | Use a whole number from 1 through 65,535, or omit the length. |
| `MySQL foreign key name exceeds 64 characters` | The generated or explicit MySQL constraint name exceeds the server limit. | Shorten the table/constraint name. |
| `add_column requires one column` | `add_column` received zero or multiple column definitions. | Add one column per call. |
| `add uniqueness with create_index after adding a column` | A unique constraint was requested as part of `add_column`, which is not supported. | Add the column, then create a unique index in a separate call. |
| `expected at least one column` / `expected an ordered list of index columns` | An index has no columns or its columns argument is not a list. | Pass a non-empty ordered list of valid column names. |
| `expected consecutive index columns` | Index column order/positions contain a gap or duplicate. | Supply columns as a normal dense Lua array. |
| `expected an index name` | An index operation has no name in its options. | Provide `name = "..."` in the index options. |
| `drop_index requires a table name` | MySQL needs the table name to remove an index. | Pass the table name when dropping the index. |

## Authentication, password, and token errors

| Error text | Meaning | What to do |
| --- | --- | --- |
| `expected a nonblank UTF-8 password of at most 1024 bytes` | A password is blank, invalid UTF-8, not a string, or longer than 1024 bytes. | Supply a non-blank UTF-8 password within 1024 bytes. The account provisioner does not enforce a minimum length. |
| `expected an email address` | The email is not a string matching the accepted address shape, is invalid UTF-8, or exceeds 254 characters. | Submit an email address of at most 254 characters with one non-space `@` separator. |
| `expected a user name of at most 255 characters` | The supplied name is blank or too long. | Supply a non-blank name of at most 255 characters. |
| `no account for this email` | A CLI account operation could not find that account. | Check the spelling and confirm the user exists in the configured database. |
| `token revocation requires authentication` | Token revocation was called without the authenticated user's current token. | Run it through an authenticated route and use `context.user`/`context.current_token` as intended. |
| `expected a bearer token` | A token verification helper received an empty or non-string token. | Pass the bearer token value, without the `Bearer ` prefix if calling the helper directly. |
| `cannot load libsodium; set LUXID_SODIUM_LIB` | Password hashing cannot find libsodium. | Install libsodium or set `LUXID_SODIUM_LIB` to the library file path. Run `luxid doctor` to check it. |
| `cannot initialize libsodium` / `cannot hash password` | The cryptographic library failed to initialize or hash a password. | Check the libsodium installation and architecture; reinstall a compatible library if needed. |
| `cannot load a versioned OpenSSL 3 libcrypto; set LUXID_OPENSSL_LIB` | Token cryptography could not find a compatible OpenSSL 3 library. | Install OpenSSL 3 or set `LUXID_OPENSSL_LIB` to its `libcrypto` file. |
| `cannot generate token` / `cannot hash token` | The cryptographic random/hash operation failed. | Check the OpenSSL library and system entropy; do not replace token generation with a weaker random source. |
| `a new password is required on stdin` | The CLI did not receive a password line from standard input. | Run the account command interactively or pipe a password securely to stdin. |

## Database errors and dependencies

| Error or symptom | Meaning | What to do |
| --- | --- | --- |
| `module 'pgmoon' not found` | PostgreSQL support is selected, but pgmoon is not in Lua's module path. | Install pgmoon for the LuaJIT/OpenResty Lua 5.1 environment and check `LUA_PATH`/`LUA_CPATH`. |
| `module 'luasql.mysql' not found` | A CLI migration/test needs the LuaSQL MySQL driver. | Install the LuaSQL MySQL rock for the same LuaJIT environment used by `luxid`. |
| `module 'resty.mysql' not found` | MySQL requests need the OpenResty MySQL driver. | Install/configure `lua-resty-mysql` and ensure its Lua files are on OpenResty's Lua path. |
| `module 'cjson' not found` | The OpenResty JSON module is unavailable. | Install/use OpenResty and verify its Lua modules are discoverable from the serving runtime. |
| `FATAL: role ... does not exist` | PostgreSQL has no role matching the configured user. | Create the role or set `PGUSER` to an existing local role. |
| `FATAL: database ... does not exist` | PostgreSQL cannot find the selected database. | Create it or set `PGDATABASE` to an existing database. |
| `password authentication failed` | PostgreSQL/MySQL rejected credentials. | Check the database's authentication configuration and the relevant user/password environment variables. |
| `no such table` / `relation ... does not exist` | The schema is missing or the wrong database is selected. | Run `luxid migrate` against the intended database and verify the selected connection settings. |
| `unable to open database file` | SQLite cannot open/create the configured file. | Create the parent directory and check write permissions; verify `LUXID_SQLITE_PATH`. |
| `database is locked` / `database is busy` | Another SQLite operation is holding a write lock. | Keep transactions short, avoid concurrent writers, and retry. Luxid sets a busy timeout, but long-held locks still need resolving. |
| `incorrect SQL parameter count` | A raw SQL statement's placeholders and provided values do not match. | Count placeholders and arguments; use Luxid's `$1`, `$2`, ... binding convention. |
| `expected a single SQL statement` | A query contains trailing SQL after its first statement. | Send one statement per database call. |
| `missing SQL parameter: N` / `unused SQL parameter: N` | MySQL SQL compilation found a placeholder/argument mismatch. | Match every `$N` placeholder to exactly one provided argument. |
| `invalid database identifier: ...` | A dynamic table or column identifier does not satisfy Luxid's safe identifier rules. | Use a lowercase identifier beginning with a letter or `_`, containing only lowercase letters, digits, and `_`. Values should be bound parameters, not identifiers. |
| `nested transactions are unsupported` | A transaction was opened while another transaction is active in the same coroutine. | Use the transaction callback already in progress rather than opening a second transaction. |
| `cannot allocate SQLite connection` | SQLite failed before a usable connection was created. | Check SQLite availability, database path, and process memory/resources. |

Database connection details are selected from `LUXID_DATABASE` and the matching settings. SQLite uses `LUXID_SQLITE_PATH`; PostgreSQL uses `PGDATABASE`, `PGHOST`, `PGPORT`, `PGUSER`, and optional `PGPASSWORD`; MySQL uses `MYSQLDATABASE`, `MYSQLHOST`, `MYSQLPORT`, `MYSQLUSER`, and optional `MYSQLPASSWORD`. Run `luxid doctor` for a summary of the active setup.

## Cache errors

| Error text | Meaning | What to do |
| --- | --- | --- |
| `LUXID_CACHE_DRIVER must be "memory" or "shared"` | An unsupported cache backend name was configured. | Set `LUXID_CACHE_DRIVER` to `memory` or `shared`, or omit it for automatic selection. |
| `shared cache is unavailable; use OpenResty with the luxid_cache shared dictionary` | Shared mode was selected outside an OpenResty worker, or the shared dictionary is absent from the server config. | Use `memory` for a standalone process, or add `lua_shared_dict luxid_cache 16m;` to the OpenResty `http` block. Luxid's bundled config already defines it. |
| `shared cache requires OpenResty's cjson.safe module` | The OpenResty JSON encoder needed by shared cache storage could not be loaded. | Use the OpenResty runtime with its standard `cjson.safe` module available. |
| `cache keys must be non-empty strings` | A key was empty or not a string. | Use a non-empty string key, preferably namespaced such as `issues:42`. |
| `cache expiration must be a positive number of seconds` | A TTL was zero, negative, or not numeric. | Pass a positive number of seconds, or omit the TTL for no expiration. |
| `cache values cannot be nil; use delete to remove a key` | `nil` was passed to `put`. | Use `delete(key)` to remove an entry; `nil` is also the miss result. |
| `cache remember requires a function` | The third argument to `remember` is not a function. | Pass a callback that computes the value on a cache miss. |
| `could not encode cached value: ...` | A value is not JSON-serializable for the OpenResty shared backend, for example it contains a cycle or unsupported Lua value. | Cache JSON-compatible values such as strings, numbers, booleans, and ordinary tables without cycles. |
| `could not store cache value: no memory` | The OpenResty shared dictionary is full and could not store the entry. | Increase the `luxid_cache` dictionary size in `config/openresty/serve.conf`, reduce cached data, or shorten TTLs. |

## Upload and storage errors

| Error text or symptom | Meaning | What to do |
| --- | --- | --- |
| `Expected multipart/form-data` | The request used a different content type. | Submit a multipart form and let your HTTP client set its boundary. With curl, use `-F 'file=@example.bin'`. |
| `Invalid multipart boundary` / `Malformed multipart upload` | The form encoding is incomplete or inconsistent. | Use your HTTP client's form encoder to generate both the body and its content type. |
| `Missing upload field: ...` / `Expected one upload for field: ...` | The route expected exactly one file under that name. | Send one file using the name passed to `context:upload`. |
| `Uploaded file exceeds ... bytes` / HTTP 413 | The file exceeds the route's limit or the full request exceeds the server limit. | Send a smaller file or adjust the route's `max_bytes` value within the server limit. |
| `invalid storage key` | The storage key contains an unsupported path segment. | Use a relative key such as `attachments/42/report.bin` based on server supplied values. |
| `cannot open storage root` / `cannot create storage directory` | The process could not access the selected local disk. | Check `LUXID_STORAGE_PATH` and the directory's permissions. |

## Email delivery errors

`engine.mail.send` returns `true` after SMTP accepts the message or `nil, error` when validation, configuration, connection, TLS, authentication, or delivery fails. Check the returned error before returning an HTTP response.

| Error text | Meaning | What to do |
| --- | --- | --- |
| `worker email requires libcurl with SMTP support` | The standalone worker could not load libcurl. | Install the system libcurl library with SMTP and TLS support on the worker host. |
| `SMTP delivery failed: ...` | Libcurl could not send the message from the worker. | Check the detail in the worker log, including the SMTP host, credentials, timeout, or CA trust as applicable. |
| `set MAIL_HOST to your SMTP server` | The SMTP hostname is not configured. | Add `MAIL_HOST` to `.env` or the server environment. |
| `MAIL_FROM must be ...` | The sender address is missing or malformed. | Set `MAIL_FROM` to a bare email address without a display name. |
| `to must be an email address or a non-empty list of addresses` / `to[N] must be ...` | A recipient is missing or malformed. | Pass one bare address or a non-empty list of bare addresses. |
| `subject must be a non-empty string` / `subject cannot contain a line break` | The subject is missing, invalid, or contains header-injection characters. | Provide a non-empty subject without CR/LF or NUL. |
| `provide a text body, an HTML body, or both` | The message has no body. | Supply `text`, `html`, or both. |
| `MAIL_PORT must be an integer from 1 to 65535` | The configured SMTP port is invalid. | Set a valid TCP port; typical values are 587 (STARTTLS) and 465 (implicit TLS). |
| `MAIL_TLS must be ...` | An unsupported SMTP security mode was configured. | Use `starttls`, `implicit`, or `none`. Keep `none` for a trusted local relay without credentials. |
| `set both MAIL_USERNAME and MAIL_PASSWORD, or leave both unset` | SMTP authentication is only partially configured. | Configure both values or remove both. |
| `SMTP authentication requires TLS` | Credentials were configured with `MAIL_TLS=none`. | Enable `starttls` or `implicit` so credentials are protected. |
| `SMTP TLS handshake failed` | TLS negotiation or certificate verification failed. | Check the SMTP host/port and CA trust. Set `LUA_SSL_TRUSTED_CERTIFICATE` to the CA bundle OpenResty should use. |
| `LUA_DNS_RESOLVER must contain DNS server IP addresses separated by spaces` | A resolver setting contains unsupported characters. | Set `LUA_DNS_RESOLVER` to one or more DNS server IP addresses separated by spaces. |
| `LUA_SSL_TRUSTED_CERTIFICATE must be a path without whitespace or Nginx syntax characters` | The CA bundle path cannot safely be placed in the generated OpenResty config. | Use an absolute path without spaces or shell/Nginx syntax characters. |
| `no resolver defined to resolve ...` | OpenResty could not resolve the SMTP hostname. | Set `LUA_DNS_RESOLVER` to a resolver reachable from the app, or configure `MAIL_HOST` with an IP address. |
| `MAIL_TIMEOUT must be an integer from 1 to 60000 milliseconds` | The SMTP timeout is out of range. | Set `MAIL_TIMEOUT` to an integer from 1 to 60000. |
| `SMTP server does not advertise STARTTLS` | STARTTLS was requested but the server did not offer it. | Use the correct TLS-enabled SMTP port or configure the server to advertise STARTTLS. |
| `SMTP ... failed with code ...` | The SMTP server rejected a protocol step or the message. | Read the server reply in the error; check credentials, sender/recipient permissions, message limits, and provider policy. |
| `could not connect to SMTP server ...` | The host is unreachable or the connection timed out/refused. | Check DNS, firewall rules, host, port, and SMTP availability. |

## Jobs and worker errors

| Error text or symptom | Meaning | What to do |
| --- | --- | --- |
| `no such table: luxid_jobs` / missing `luxid_jobs` table | The queue migration has not been applied. | Run `luxid migrate`. If you wrote job files by hand and have no queue migration, run `luxid gen queue-migration` first. |
| `could not load job handler from src/jobs/...` | The handler file is missing, contains invalid Lua, or raised an error while loading. | Check the job name and file path, then read the Lua error in the worker log. |
| `src/jobs/... must return a job handler function` | The worker loaded the file but did not get a callable handler. | End the file with `return function(payload) ... end`. |
| `no handler registered for job ...` | The job uses a name outside the filename convention and has no manually registered handler. | Register the exact name with `Jobs.register`, or enqueue a lowercase name using letters, digits, and underscores and provide its matching file. |
| `job payload must be JSON-compatible` | The queued payload contains a value JSON cannot encode. | Pass a table composed of strings, numbers, booleans, and nested tables. |
| `job payload must be a table` | `Jobs.push` received a non-table payload. | Pass a table of JSON-compatible fields, such as `{ order_id = 42 }`. |
| `job attempts must be an integer from 1 to 100` | A retry count is outside the supported range. | Set `attempts` to a whole number from 1 to 100. |
| `job delay must be a whole number from 0 to 31536000 seconds` | A delayed job has an invalid delay. | Set `delay` to a whole number of seconds, from 0 to one year. |
| `Job will retry ...` | A handler raised an error and attempts remain. | Read the logged failure, fix the handler or its dependencies, and let the worker retry with backoff. |
| `Failed permanently ...` | All configured attempts failed; the row is retained with its last error. | Inspect it with `luxid jobs failed` and retry it with `luxid jobs retry <id>` after fixing the cause. |
| `cannot load src/schedule.lua` | The scheduler could not read or compile its task list. | Run `luxid gen schedule` if the file is missing. Otherwise, fix the Lua error shown in the message. |
| `no such table: luxid_schedule_runs` / missing `luxid_schedule_runs` table | The scheduler migration has not been applied. | Run `luxid gen schedule` and then `luxid migrate` before running the schedule. |
| `route model binding has no parameter :...` | The binding name does not match a parameter on the mounted route. | For a path like `/:todo`, use `Router.bind("todo", Todo)`. |
| A job runs more than once | A worker may stop after performing an external action but before recording completion, or its lease may expire during long work. | Make handlers idempotent and call `Jobs.heartbeat()` periodically during long-running handlers. |

## CLI, generator, and upgrade errors

| Error text or symptom | Meaning | What to do |
| --- | --- | --- |
| `expected ... to end with return app so Luxid can add the controller mount` | The generator could not find the application’s final return statement. | Bind the application to `app` and end the file with a standalone `return app`, then run the generator again. |
| `Expected an application directory name such as tracker or issue-tracker` | The `new` command name contains unsupported characters or starts incorrectly. | Use letters/digits followed by letters, digits, `_`, or `-`. |
| `expected a plural controller name such as projects or project_tasks` | The controller name is not lowercase plural text in the accepted form. | Use a name such as `projects` or `project_tasks`; names are limited to 63 characters. |
| `expected a controller name matching the model table convention` | The controller's singular model name cannot be inferred consistently from its plural form. | Use a simple plural name whose singular form is a valid model/table name, such as `issues` or `project_tasks`. |
| `configure app.migrations_dir to generate discoverable migrations` | The app's migration configuration prevents generator discovery. | Set `app.migrations_dir` to the directory containing discoverable migration files. |
| `cannot locate the Luxid CLI` | The CLI could not resolve its own executable path. | Invoke the installed `luxid` executable directly and ensure it is not a broken symlink. |
| `could not launch sh` | The CLI could not start a shell helper. | Check that `sh` is on your PATH. |
| `Usage: luxid ...` / exit status `2` | The command or its arguments do not match a supported form. | Run `luxid` for command usage and copy the syntax shown there. |
| `upgrade failed: ...` | A file operation or system command in upgrade failed. | Read the underlying command error; check app permissions, disk space, and the app's `.luxid` directory. |
| `cannot lock app directory` | Another upgrade is running or the app directory cannot be locked. | Wait for the active upgrade; check filesystem permissions and retry. |
| `expected a framework release link` | The app does not have the release link structure expected by the upgrade command. | Use the CLI release that matches the app's install state or follow the upgrade path documented for that version. |
| `missing app ...` | An expected app file/directory is absent. | Restore the app file or directory before upgrading. |
| `cannot create ...`, `cannot stage release`, `cannot open ...` | The release could not be staged or activated on disk. | Check permissions and disk space; close processes that may be changing the app directory and retry. |
| `doctor: ... not found` or a failed doctor check | A required app file, module, runtime, or database check failed. | Read the reported item and detail; install/configure that dependency or fix the app/database settings, then rerun `luxid doctor`. |
| `expected a port from 1 to 65535` | `luxid dev --port` received an invalid value. | Pass an integer between 1 and 65535, such as `luxid dev --port 8080`. |
| `A Luxid development worker stopped` | A worker exited and Luxid stopped the other development processes. | Read the worker error above the message. For missing queue tables, run `luxid migrate`, then start `luxid dev` again. |

## Framework API and programming errors

| Error text | Meaning | What to do |
| --- | --- | --- |
| `expected a model and a policy` | `app:policy` received invalid arguments. | Pass a model table and a table of policy functions. |
| `policy already registered` | A policy was registered twice for the same model. | Keep one registration per model. |
| `cannot load factory at src/factories/...` | The factory file is missing or Lua could not load it. | Run `luxid gen factory <model-table>` if the file is missing, or fix the Lua error in that file. |
| `factory definition must return a table of attributes` | The factory function returned a value that the model cannot use as attributes. | Return a table keyed by model fields. |
| `cannot load seeder at src/seeders/...` | The seeder file is missing or Lua could not load it. | Check the name passed to `luxid seed` or create the file with `luxid gen seeder <name>`. The default name is `database`. |
| `src/policies/... needs a matching model at src/models/...` | Luxid found a policy file without a model of the same name. | Match the policy filename to the intended model filename or add the missing model file. |
| `src/policies/... must return a table of policy rules` | The policy module returned something other than a table. | Return a table keyed by action name, such as `{ edit = can_edit }`. |
| `expected a value or an operator and value` | A query builder method was called with the wrong argument count. | Follow the method signature shown in the query guide. |
| `expected up or down` | Internal migration direction is invalid. | Use the supported CLI migration commands. |
| `invalid response` or `finished without a response` | A controller/middleware chain did not return a valid Luxid response. | Ensure a handler returns a response, and middleware returns `nil` only when the next handler should run. |
| Any unlisted `assertion failed!` | A Lua assertion failed without a custom message. | Read the source filename and line in the CLI error or development traceback. That location identifies the violated assumption; inspect the inputs and API call at that line. |

## Getting useful diagnostic information

1. Run `luxid doctor` from the app root.
2. For a failing request in development, copy the `detail` and first relevant application frame from `traceback`.
3. Check the OpenResty error log printed by `luxid dev` for the same method and path.
4. For schema errors, run `luxid migrate` and verify the app is using the expected database.
5. Before deploying, set `LUXID_ENV=production`; inspect server logs instead of returning implementation details to clients.
