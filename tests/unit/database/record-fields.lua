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
for _, input in ipairs({ { rank = 2.5, done = true }, { rank = 0, done = 1 }, { rank = "0", done = false },
    { rank = 2147483648, done = false }, { rank = -1, done = true } }) do
    assert(client:post("/cards", input).status == 422)
end
local result = client:post("/cards", { rank = 0, done = false })
assert(result.status == 201 and result.body.rank == 0 and result.body.done == false)
local projected = Card:where("done", false):select("rank", "done"):first()
assert(projected.rank == 0 and projected.done == false and projected.id == nil)
assert(not pcall(projected.delete, projected))
assert(not pcall(Card.select, Card, "unknown"))
local loaded = Card:select("id", "board_id", "done"):with("board"):paginate().data[1]
assert(loaded.board.name == "Personal" and loaded.rank == nil)
assert(loaded:update({ done = true }).done == true)
assert(Card:find(loaded.id).done == true)
assert(not pcall(Card.create, Card, { board_id = board.id, rank = 0, done = true }))
assert(not pcall(Card.create, Card, { board_id = -1, rank = 1 }))
assert(loaded:delete() and Card:count() == 0)
assert(Card:create({}).done == false)
schema:drop_index("cards_rank_idx")
schema:drop_column("cards", "board_id")
schema:drop_table("cards")
schema:drop_table("boards")
print("Typed request, record and migration checks passed")
