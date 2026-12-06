local json = require("cjson")
local url = require("socket.url")
local Host = require("benchmarks.release.host")
local User = require("examples.users.model")
local Auth = require("luxid.auth.auth")

local function call(method, path, expected, body, token, content_type)
    local status, data, headers = Host.request(18081, method, path, body, token, content_type)
    assert(status == expected, ("%s %s returned %d, expected %d"):format(method, path, status, expected))
    return data, headers
end

local function verify(actual, expected)
    assert(Host.equal(actual, expected), json.encode(actual))
end

verify(call("GET", "/issues/1", 200), { id = 1, title = "First issue", status = "closed" })
verify(call("GET", "/issues", 200), { data = {}, next_cursor = json.null })
call("GET", "/issues/2", 404)

local user = User:create({ name = "Sam" })
Auth.add_credentials(user.id, "http@example.test", "smoke test passphrase")
local token = call("POST", "/tokens", 201, {
    email = "http@example.test", password = "smoke test passphrase",
}).token
for attempt = 2, 11 do
    local _, headers = call("POST", "/tokens", attempt <= 10 and 422 or 429, {})
    if attempt == 11 then
        local retry = assert(tonumber(headers["retry-after"]))
        assert(retry >= 1 and retry <= 60)
    end
end
local sibling = Auth.issue(user.id)
local other = Auth.issue(User:create({ name = "Lee" }).id)

call("POST", "/issues", 401, {})
call("POST", "/issues", 400, "{", token)
call("POST", "/issues", 400, "[]", token)
call("POST", "/issues", 415, "{}", token, "text/plain")
call("POST", "/issues", 422, {}, token)
verify(call("POST", "/issues", 201, { title = "Open issue", author_id = 999 }, token),
    { id = 2, title = "Open issue", status = "open" })
verify(call("GET", "/issues", 200), {
    data = { { id = 2, title = "Open issue", status = "open", author = { id = 1, name = "Sam" } } },
    next_cursor = json.null,
})
call("POST", "/issues/2/close", 401, "")
call("POST", "/issues/999/close", 404, "", token)

local function edit(status, fields, auth)
    return call("PATCH", "/issues/2", status, fields, auth or token)
end

assert(edit(200, { description = "Keep" }).description == "Keep")
edit(403, { description = json.null }, other)
assert(edit(200, { title = "Renamed" }).description == "Keep")
edit(422, { title = json.null })
edit(422, { title = "Discard", author_id = 2 })
verify(call("GET", "/issues/2", 200), { id = 2, title = "Renamed", description = "Keep", status = "open" })
verify(edit(200, { description = json.null }), { id = 2, title = "Renamed", status = "open" })
call("POST", "/issues/2/close", 403, "", other)
assert(call("GET", "/issues/2", 200).status == "open")
local closed = { id = 2, title = "Renamed", status = "closed" }
verify(call("POST", "/issues/2/close", 200, "", token), closed)
verify(call("POST", "/issues/2/close", 200, "", token), closed)
verify(call("GET", "/issues", 200), { data = {}, next_cursor = json.null })

local ids = {}
for index = 0, 20 do
    ids[#ids + 1] = call("POST", "/issues", 201, { title = "Page " .. index }, token).id
end
local first = call("GET", "/issues", 200)
assert(#first.data == 20 and type(first.next_cursor) == "string")
for index, issue in ipairs(first.data) do assert(issue.id == ids[#ids - index + 1]) end
call("POST", "/issues", 201, { title = "New between pages" }, token)
local second = call("GET", "/issues?after=" .. url.escape(first.next_cursor), 200)
assert(#second.data == 1 and second.data[1].id == ids[1] and second.next_cursor == json.null)
call("GET", "/issues?after=bad", 400)

local revoked = call("DELETE", "/tokens/current", 204, nil, token)
assert(revoked == nil)
call("POST", "/issues", 401, { title = "Revoked" }, token)
call("POST", "/issues", 201, { title = "Still active" }, sibling)
