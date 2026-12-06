local Database = require("engine.database.database")

local Rejection = require("engine.http.rejection")

local Query = {}
Query.__index = Query

local operators = { ["="] = true, ["<>"] = true, ["!="] = true, ["<"] = true,
    ["<="] = true, [">"] = true, [">="] = true }
