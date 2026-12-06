local Test = require("engine.testing.test")
local auth = require("engine.auth.auth")
local Issue = require("examples.issues.model")
local User = require("examples.users.model")
local app = require("examples.issues.application")

local client = Test.client(app)
local sam = User:create({ name = "Sam" })
local lee = User:create({ name = "Lee" })
local password = "A test passphrase with spaces"
auth.add_credentials(sam.id, "Sam@example.test", password)
local wrong = client:post("/tokens", { email = "sam@example.test", password = "wrong" })
local unknown = client:post("/tokens", { email = "missing@example.test", password = password })
assert(wrong.status == 401 and unknown.status == 401 and wrong.body.error == unknown.body.error)
assert(client:post("/tokens", { email = "sam@example.test" }).status == 422)
local system_time = os.time
local issued_at = system_time()
os.time = function() return issued_at end
local login = client:post("/tokens", { email = "SAM@example.test", password = password })
assert(login.status == 201 and #login.body.token == 64)
assert(login.body.expires_at == issued_at + 2592000)
local as_sam = client:bearer(login.body.token)
local as_lee = client:bearer(auth.issue(lee.id))

local created = as_sam:post("/issues", { title = "Original title" })
assert(created.status == 201)
local id = created.body.id
local path = "/issues/" .. id
assert(Issue:find(id).author_id == sam.id)
assert(client:patch(path, { title = "Anonymous edit" }).status == 401)
assert(as_lee:patch(path, { title = "Changed by Lee" }).status == 403)
assert(Issue:find(id).title == "Original title")

local edited = as_sam:patch(path, { title = "Changed by Sam", description = "Details" })
assert(edited.status == 200 and edited.body.title == "Changed by Sam")
assert(Issue:find(id).title == "Changed by Sam")
assert(as_sam:patch(path, { description = Test.NULL }).status == 200)
assert(Issue:find(id).description == nil)
assert(client:get(path).body.title == "Changed by Sam")
assert(client:get("/issues", { after = "invalid" }).status == 400)

assert(as_sam:delete("/tokens/current").status == 204)
assert(as_sam:post("/issues", { title = "Revoked" }).status == 401)
assert(as_lee:post("/issues", { title = "Still active" }).status == 201)
local expiring = client:post("/tokens", { email = "sam@example.test", password = password })
assert(expiring.status == 201 and expiring.body.expires_at == issued_at + 2592000)
local expiring_client = client:bearer(expiring.body.token)
os.time = function() return expiring.body.expires_at - 1 end
assert(expiring_client:post("/issues", { title = "Before expiry" }).status == 201)
local count = Issue:count()
os.time = function() return expiring.body.expires_at end
assert(expiring_client:post("/issues", { title = "At expiry" }).status == 401)
assert(Issue:count() == count)
os.time = system_time
local Database = require("engine.database.database")
local routes = require("engine.http.router").new()
