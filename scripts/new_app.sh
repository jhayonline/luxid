#!/bin/sh
set -eu

name=$1
root=$(cd "$(dirname "$0")/.." && pwd -P)
engine="$root/src/engine"
. "$root/scripts/banner.sh"
case "$(pwd -P)/" in
    "$engine/"*)
        luxid_error 'Create the application outside the engine directory.' 'Change to the directory where you keep projects and run luxid new there.'
        exit 1
        ;;
esac

if ! failure=$(mkdir "./$name" 2>&1); then
    if [ -e "./$name" ] || [ -L "./$name" ]; then
        luxid_error "The path $name already exists." 'Choose a different project name or open the existing project.'
    else
        luxid_error "$failure" 'Check that you can create directories in the current location.'
    fi
    exit 1
fi
cd "./$name"
cleanup() {
    rm -rf .luxid src
    rm -f .gitignore README.md AGENTS.md .luarc.json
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
cp "$root/resources/agent/AGENTS.md" AGENTS.md
cp "$root/resources/templates/luarc.json" .luarc.json
trap - EXIT HUP INT TERM
luxid_banner "$root"
if luxid_terminal; then
    luxid_heading "Created $name"
    printf '  Project guide  '
    luxid_style '4;36' "$name/README.md"
    printf '\n\n'
    luxid_heading 'Next steps'
    luxid_row 27 "cd $name" 'Open the project directory'
    luxid_row 27 'luxid doctor' 'Check your local setup'
    luxid_row 27 'luxid gen controller todos' 'Generate a starter endpoint'
    luxid_row 27 'luxid migrate' 'Apply database migrations'
    luxid_row 27 'luxid dev' 'Start the development server'
    printf '\n'
else
    printf 'Created %s\n' "$name"
    printf '%s\n' "See $name/README.md for the full walkthrough." "" \
        "  cd $name" "  luxid doctor" "  luxid gen controller todos" "  luxid migrate" "  luxid dev"
fi
