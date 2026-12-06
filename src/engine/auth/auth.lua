local Database = require("engine.database.database")

local text_length = require("engine.validation.validation").text_length
local Auth = {}
local tokens = (Database.sqlite or Database.mysql) and require("engine.database.drivers.sqlite_token")
local digest_sql = tokens and "$1" or "sha256(convert_to($1, 'UTF8'))"
