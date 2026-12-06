#!/bin/sh
set -eu

name=$1
root=$(cd "$(dirname "$0")/.." && pwd -P)
engine="$root/src/engine"
case "$(pwd -P)/" in
    "$engine/"*) echo "Create the application outside the engine directory" >&2; exit 1 ;;
esac

mkdir "./$name" || exit 1
cd "./$name"
cleanup() {
    rm -rf .luxid src
    rm -f .gitignore README.md
    rm -f .env .env.example
    rmdir storage 2>/dev/null || :
    rmdir "../$name" 2>/dev/null || :
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
mkdir -p src/controllers src/migrations src/models src/policies src/jobs src/tests src/services src/factories src/seeders src/requests storage
mkdir -p .luxid/releases/bundled/src
cp -R "$root/bin" "$root/scripts" "$root/config" "$root/resources" .luxid/releases/bundled/
cp -R "$engine" .luxid/releases/bundled/src/engine
ln -s releases/bundled .luxid/current
cat > src/application.lua <<'LUA'
local App = require("engine.core.app")

local app = App.new({
    database = {
        driver = "sqlite",
        path = "storage/development.sqlite3",
    },
})
app.migrations_dir = "src/migrations"

return app
LUA
cat > .gitignore <<'EOF'
.env
storage/*.sqlite
storage/*.sqlite-*
storage/*.sqlite3
storage/*.sqlite3-*
storage/files/
EOF
cat > .env.example <<'EOF'
LUXID_ENV=development
LUXID_DATABASE=sqlite
LUXID_SQLITE_PATH=storage/development.sqlite3
EOF
cp .env.example .env
{
    printf '# %s\n' "$name"
    cat "$root/resources/templates/README.md"
} > README.md
trap - EXIT HUP INT TERM
printf 'Created %s\n' "$name"
printf '%s\n' "Next steps:" "1. cd $name" "2. Run luxid doctor to check your setup." "3. Run luxid gen controller todos to generate a model, controller, test, and migration." "4. Run luxid dev to start the development server."
