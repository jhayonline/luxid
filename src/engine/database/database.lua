local Errors = require("engine.core.errors")
local Database = { NULL = {} }
local sqlite
local mysql
local main = {}
local transactions = setmetatable({}, { __mode = "k" })
