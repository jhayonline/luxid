local Database = require("engine.database.database")
local identifier = Database.identifier

local Schema = {}
Schema.__index = Schema
local Columns = {}
Columns.__index = Columns
local Column = {}
Column.__index = Column
