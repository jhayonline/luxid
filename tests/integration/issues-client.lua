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
