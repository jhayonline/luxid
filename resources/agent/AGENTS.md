# Working on this Luxid app

Run Luxid commands from the project root. The app uses the Luxid release bundled under `.luxid/current/`. Run `luxid --version` to confirm the active version and `luxid agent docs` to see the reference topics shipped with that version.

- Start at `src/application.lua`. Follow its controller mounts to find the code for an endpoint.
- A controller exports `route()`. Handlers and middleware take one `context` argument. Middleware continues by returning nothing.
- Put models in `src/models/`, schema changes in `src/migrations/`, shared validation in `src/requests/`, and request tests in `src/tests/`. Follow the existing app conventions before adding new patterns.
- Use `luxid gen controller todos` when adding a resource with a controller, model, migration, and test. It adds the controller mount automatically.
- Use `luxid routes` to verify routing and `luxid test` to exercise the app against a disposable database. Use `luxid doctor` to diagnose local setup.
- Run `luxid migrate` explicitly when you intend to change the configured database. Check which environment you are in before running it.
