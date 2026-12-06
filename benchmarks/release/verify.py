import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing, ExitStack
import http.client
from pathlib import Path
import shutil
import tempfile
import threading

from host import ROOT, database, nginx, request, run, server, sql


def fixture(directory):
    cli = ROOT / "bin/luxid"
    run([cli, "new", "app"], cwd=directory)
    app = directory / "app"
    run([cli, "gen", "auth"], cwd=app)
    run([cli, "gen", "controller", "issues"], cwd=app)
    for name, target in (("model", "models/issues"), ("controller", "controllers/issues"),
                         ("policy", "services/issues_policy")):
        text = (ROOT / "examples/issues" / (name + ".lua")).read_text()
        (app / "src" / (target + ".lua")).write_text(
            text.replace("examples.users.model", "src.models.auth")
                .replace("examples.issues.model", "src.models.issues"))
    (app / "src/tests/issues.lua").write_text('''local client = require("engine.testing.test").client(require("engine.core.project").load())
local response = client:get("/issues")
assert(response.status == 200 and response.is_page and #response.body.data == 0)
''')
