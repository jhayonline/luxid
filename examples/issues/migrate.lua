local Migrations = require("luxid.database.migrations.migrations")

local count = Migrations.run(require("examples.issues.application").migrations_dir, arg[1] or "up")

print(string.format("%d migration(s) applied", count))
