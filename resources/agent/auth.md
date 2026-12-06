# Auth, policies, and validation

Run `luxid gen auth` to scaffold the token endpoints and auth migration. Apply the migration explicitly with `luxid migrate`. Add `require("engine.auth.auth").required` before a protected handler to populate `context.user`.

Keep record-level authorization in `src/policies/` and call `context:authorize(action, record)` in the handler. A policy filename matches its model filename.

Use `luxid gen request create_todo` for reusable validation under `src/requests/`. Pass the returned definition to `context:validate(require("src.requests.create_todo"))`. The validator supports string, integer, and boolean fields.
