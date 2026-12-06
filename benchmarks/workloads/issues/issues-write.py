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


def sample(connections, requests):
    before = int(sql("SELECT count(*) FROM issues"))
    command = [
        "curl", "-q", "--silent", "--noproxy", "*", "--http1.1", "--parallel",
        "--parallel-max", str(connections), "--max-time", "15", "--output", os.devnull,
        "--header", "@-", "--header", "Content-Type: application/json",
        "--data-binary", '{"title":"Benchmark issue"}',
        "--write-out", "%{response_code} %{exitcode} %{time_total}\\n",
        f"http://127.0.0.1:18083/issues#[1-{requests}]",
    ]
    start = time.monotonic()
    run = subprocess.run(command, input=f"Authorization: Bearer {os.environ['LUXID_WRITE_TOKEN']}\n",
                         text=True, stdout=subprocess.PIPE)
    elapsed = time.monotonic() - start
    rows = int(sql("SELECT count(*) FROM issues")) - before
    latencies = []
    http_errors = transport_errors = 0
    for line in run.stdout.splitlines():
        status, error, seconds = line.split()
        if int(error):
            transport_errors += 1
        elif status != "201":
            http_errors += 1
        else:
            latencies.append(float(seconds))
    successes = len(latencies)
    missing = requests - successes - http_errors - transport_errors
    latencies.sort()
    p99 = f"{1000 * latencies[math.ceil(0.99 * successes) - 1]:.2f} ms" if successes else "n/a"
    print(f"{connections:2} connections | {successes / elapsed:.1f} writes/s | p99 {p99} | "
          f"201s {successes} | new rows {rows} | HTTP errors {http_errors} | "
          f"transport errors {transport_errors} | missing reports {missing}", flush=True)
    return run.returncode == 0 and successes == requests and missing == 0 and rows == successes


def dispatch_sample(workers, requests):
    before = sql("SELECT count(*) FROM issues")
    timings = []
    starts, finishes = [], []
    with ExitStack() as stack:
        processes = []
        for index in range(workers):
            count = requests // workers + (index < requests % workers)
            proc = subprocess.Popen(["luajit", "benchmarks/workloads/issues/issues-write-worker.lua", str(count)],
                                    stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
            stack.callback(proc.wait)
            stack.callback(proc.kill)
            processes.append(proc)
        for proc in processes:
            if proc.stdout.readline().strip() != "ready":
                raise RuntimeError("SQLite worker failed to initialize")
        for proc in processes:
            proc.stdin.write("go\n")
            proc.stdin.close()
        for proc in processes:
            start, finish = proc.stdout.readline().split()
            starts.append(float(start))
            finishes.append(float(finish))
            timings.extend(map(float, proc.stdout))
            if proc.wait():
                raise RuntimeError("SQLite worker failed")
    rows = sql("SELECT count(*) FROM issues") - before
    elapsed = max(finishes) - min(starts)
    timings.sort()
    successes = len(timings)
    p99 = f"{1000 * timings[math.ceil(.99 * successes) - 1]:.2f} ms" if successes else "n/a"
    print(f"{workers:2} Lua processes | {successes / elapsed:.1f} writes/s | p99 {p99} | "
          f"201s {successes} | new rows {rows} | failed requests {requests - successes}", flush=True)
    return successes == rows == requests


if __name__ == "__main__":
    measure = dispatch_sample if sys.argv[1:] == ["--dispatch"] else sample
    failed = False
    for concurrency in (1, 8, 32):
        sql("DELETE FROM issues" if "LUXID_SQLITE_PATH" in os.environ else "TRUNCATE issues RESTART IDENTITY")
        print("Warm-up (256 requests)", flush=True)
        warm_ok = measure(concurrency, 256)
        print("Measured (4096 requests)", flush=True)
        measured_ok = measure(concurrency, 4096)
        failed |= not (warm_ok and measured_ok)
    if failed:
        raise SystemExit("Write benchmark failed its response or persistence check")
