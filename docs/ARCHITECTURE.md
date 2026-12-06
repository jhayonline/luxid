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
