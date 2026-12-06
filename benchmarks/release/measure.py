import argparse
from collections import defaultdict
from contextlib import closing, nullcontext
import http.client
import json
import os
from pathlib import Path
import platform
import resource
import statistics
import subprocess
import tempfile

from host import ROOT, database, nginx, output, request, run, server, sql

HERE = Path(__file__).resolve().parent
EXPECTED = {"id": 1, "title": "First issue"}


def emit(kind, **values):
    print(json.dumps({"record":kind, **values}), flush=True)

