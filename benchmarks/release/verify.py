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
