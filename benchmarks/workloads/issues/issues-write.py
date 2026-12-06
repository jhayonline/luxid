import math
import os
import sqlite3
import sys
from contextlib import ExitStack, closing
import subprocess
import time


def sql(statement):
    if "LUXID_SQLITE_PATH" in os.environ:
        with closing(sqlite3.connect(os.environ["LUXID_SQLITE_PATH"])) as db:
            with db:
                row = db.execute(statement).fetchone()
                return row[0] if row else None
    return subprocess.check_output(
        ["psql", "-XAt", "-v", "ON_ERROR_STOP=1", "-c", statement], text=True
    ).strip()

