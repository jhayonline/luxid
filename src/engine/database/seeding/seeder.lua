local Files = require("engine.storage.data_files")
local Seeder = {}
local directory = "src/seeders"

function Seeder.generate(name)
    return Files.generate(directory, name, "return function()\nend\n")
end

function Seeder.run(name)
    local seed = Files.load(directory, name or "database", "seeder")
    seed()
end

return Seeder
