# Install Luxid

Luxid runs on macOS and Linux. Install LuaJIT and OpenResty with your system package manager and make both commands available on your PATH. Install the SQLite, libsodium, and OpenSSL libcrypto shared libraries for the default database and password hashing. Luxid uses OpenResty's Lua CJSON module or a Lua 5.1 compatible Lua CJSON installation.

## Install the preview

Download the installer from the tagged release, then run it with the version you want.

```sh
curl -fLO https://github.com/jhayonline/luxid/releases/download/v0.1.0-preview.2/install.sh
sh install.sh 0.1.0-preview.2
export PATH="$HOME/.local/bin:$PATH"
luxid --version
```

Add the PATH line to your shell startup file to keep it across terminal sessions. The installer checks the archive's SHA-256 checksum, stores the release in `~/.local/share/luxid/releases/` by default, and links the CLI into `~/.local/bin`. Set `LUXID_INSTALL_DIR` and `LUXID_BIN_DIR` before installation to choose different directories.

## Create an API

```sh
luxid new todo-api
cd todo-api
luxid doctor
luxid gen controller todos
luxid migrate
luxid test
luxid dev
```

Open `http://127.0.0.1:8080/todos` to see the generated API. [Build a Todo API](TUTORIAL.md)

## Upgrade an app

Install the version you want, stop the development server, and run `luxid upgrade .` from the app directory. This switches the release bundled with the app. Run `luxid migrate` if the app has pending migrations, then restart it.

## Update the CLI

Run `luxid update self` from anywhere to install the newest available GitHub prerelease. The CLI skips older releases and only selects prereleases that include the installer, archive, and checksum. Each app keeps its bundled version until you run `luxid upgrade .` inside it.

If your installed version predates this command, run the installer for a newer release once.

## Build a release archive

From a Luxid checkout, run `distribution/package.sh <git-ref> <output-directory>`. It packages the framework from the chosen commit and writes the archive, its SHA-256 checksum, and the installer. Attach those three files to the GitHub Release tagged `v<version>`, using the version from `src/luxid/VERSION`.
