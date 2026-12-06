# Luxid Errors

This guide explains the errors Luxid currently creates and the usual way to resolve them. It covers framework and bundled feature messages in this source tree. Lua, OpenResty, the operating system, and database drivers can produce additional wording that depends on their versions; those messages are included where they are common, but no framework can list every possible external error.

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
