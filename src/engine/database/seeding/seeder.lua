local Files = require("engine.storage.data_files")
local Seeder = {}
local directory = "src/seeders"

function Seeder.generate(name)
    return Files.generate(directory, name, "return function()\nend\n")
end
