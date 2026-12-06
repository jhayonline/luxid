local Database = require("engine.database.database")
local Model = require("engine.database.orm.model")
local Test = require("engine.testing.test")
local schema = require("engine.database.schema").new(Database.query)
local router = require("engine.http.router").new()
local app = require("engine.core.app").new()

schema:create_table("boards", function(columns)
    columns:id()
    columns:string("name"):unique()
end)
schema:create_table("cards", function(columns)
    columns:id()
    columns:integer("rank"):default(0)
    columns:boolean("done"):default(false)
end)
schema:add_column("cards", function(columns)
    columns:integer("board_id"):nullable():references("boards")
end)
schema:create_index("cards", { "board_id", "rank" }, { name = "cards_rank_idx", unique = true })

local field = Model.field
local Board = Model.define("Board", { id = field.integer(), name = field.string() })
local Card = Model.define("Card", {
    id = field.integer(),
    board_id = field.integer():nullable(),
    rank = field.integer(),
    done = field.boolean(),
})
Card:belongs_to("board", { model = "Board", foreign_key = "board_id" })
local board = Board:create({ name = "Personal" })
router:post("/", function(context)
    local input = context:validate({
        rank = { type = "integer", required = true, min = 0 },
        done = { type = "boolean", required = true },
    })
    input.board_id = board.id
    return context:json(Card:create(input), 201)
end)
app:mount("/cards", router)
local client = Test.client(app)
