-- From the repository root, source scripts/lua_path.sh before starting LuaJIT.
local app = require("benchmarks.micro.application")

local function direct()
    return { status = 200, body = { id = 1, title = "First issue" } }
end

local function dispatch()
    return app:dispatch("GET", "/issues/1")
end

local iterations = 2000000
local rounds = 9

local function sample(handler, count)
    collectgarbage("collect")
    local responses = {}
    local start = os.clock()
    for index = 1, count do
        -- Keep recent responses observable so the JIT materializes the tables.
        responses[index % 256 + 1] = handler()
    end
    local elapsed = os.clock() - start
    for _, response in ipairs(responses) do
        assert(response.status == 200 and response.body.id == 1 and response.body.title == "First issue")
    end
    return elapsed * 1e9 / count
end

sample(direct, 100000)
sample(dispatch, 100000)
local bare, routed, differences = {}, {}, {}
for round = 1, rounds do
    if round % 2 == 1 then
        bare[round] = sample(direct, iterations)
        routed[round] = sample(dispatch, iterations)
    else
        routed[round] = sample(dispatch, iterations)
        bare[round] = sample(direct, iterations)
    end
    differences[round] = routed[round] - bare[round]
    print(string.format("Round %d: direct %.1f, dispatch %.1f CPU ns/call", round, bare[round], routed[round]))
end

local function median(samples)
    table.sort(samples)
    return samples[(#samples + 1) / 2]
end

print(string.format("Median CPU ns/call: direct %.1f, dispatch %.1f, paired overhead %.1f",
    median(bare), median(routed), median(differences)))
