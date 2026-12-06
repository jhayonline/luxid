# Luxid architecture

Luxid is a Lua backend framework that runs on LuaJIT and OpenResty. This document describes the implementation in this repository at version `0.1.0-dev.1`. It focuses on the code that exists today; planned features such as HTML views and browser sessions are not implemented here.

## 1. Design at a glance

Luxid combines a small request runtime with application-owned controllers, models, and migrations:

- A controller owns the routes it handles and returns a `Router` from `route()`.
- `src/application.lua` mounts routers under URL prefixes and registers model policies.
- A handler and middleware both receive one `context` argument.
- A handler returns a response table to finish the request. Returning `nil` passes control to the next handler.
- Models are declared with typed fields and use the Active Record API for querying and persistence.
- Migrations create or change the application's database schema.
- Jobs are stored durably in the configured database and claimed by independent worker processes.
- PostgreSQL and MySQL are server database options. SQLite is the default for new apps and is available for local development and tests.

```mermaid
flowchart TD
    CLI[luxid CLI] -->|dev| SH[scripts/serve.sh]
    SH --> OR[OpenResty worker]
    OR --> APP[src/application.lua loaded at startup]
    APP --> MOUNT[Mounted controller routers]
    MOUNT --> MATCH[Prebuilt exact and dynamic route indexes]
    MATCH --> CTX[Fresh context for request]
    CTX --> MW[Middleware and controller handlers]
    MW -->|Model calls| DB[engine.database.database]
    DB --> PG[pgmoon / PostgreSQL]
    DB --> MY[resty.mysql / MySQL]
    DB --> SQ[SQLite FFI adapter]
    MW --> RESP[Response table]
    RESP --> JSON[engine.runtime.openresty encodes JSON]
```

## 2. Repository layout

`src/application.lua` is the app loaded by application commands run from this checkout. It points to `examples/issues`. New apps use `src/application.lua` alongside `src/controllers/`, `src/models/`, `src/policies/`, `src/migrations/`, `src/jobs/`, `src/tests/`, and `src/services/`. The checkout keeps the engine in `src/engine/`, the executable in `bin/luxid`, and shell helpers in `scripts/`. Generated apps bundle these framework files under `.luxid/current/`.

### Application files

| Path | Responsibility |
| --- | --- |
| `src/application.lua` | Creates the app, chooses its migration directory, registers policies, and mounts controllers. |
| `examples/issues/controller.lua` | Defines the issue JSON routes and their actions. |
| `examples/issues/model.lua` | Declares the Issue fields, author relationship, and `close()` behavior. |
| `examples/issues/policy.lua` | Allows only the author to edit or close an issue. |
| `examples/issues/migrations/` | Numbered migrations for issues, authors, tokens, indexes, credentials, and token expiry. |
| `examples/tokens/controller.lua` | Defines sign-in, revocation, and password-change endpoints. |
| `examples/users/model.lua` | Declares the user model used by the examples. |

### Engine modules
