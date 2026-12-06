# Luxid Errors

This guide explains the errors Luxid currently creates and the usual way to resolve them. It covers framework and bundled feature messages in this source tree. Lua, OpenResty, the operating system, and database drivers can produce additional wording that depends on their versions; those messages are included where they are common, but no framework can list every possible external error.

## HTTP responses

| Response | Meaning | What to do |
| --- | --- | --- |
| `400 Invalid or truncated query parameters` | Query parameters could not be read completely. | Check the URL query string for malformed or repeated values and make sure the request is not truncated by a proxy. |
| `400 Expected a JSON object` | The request has no JSON object body, or its first non-space character is not `{`. | Send a JSON object such as `{}` and set `Content-Type: application/json`. |
| `400 Invalid JSON` | The body could not be decoded as JSON. | Check commas, quotes, braces, and escaping; validate the body with a JSON parser. |
