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


def prepare_file_descriptors():
    soft, hard = resource.getrlimit(resource.RLIMIT_NOFILE)
    target = min(max(soft, 4096), hard)
    if target > soft:
        resource.setrlimit(resource.RLIMIT_NOFILE, (target, hard))


def versions(frameworks, env):
    result = {"platform":platform.platform(), "arch":platform.machine(), "cpu_count":os.cpu_count(),
              "go":output(["go","version"]), "luxid":output([ROOT/"bin/luxid","--version"]),
              "luajit":output(["luajit","-v"]), "openresty":output(["openresty","-v"], stderr=subprocess.STDOUT)}
    result["file_descriptor_limits"] = resource.getrlimit(resource.RLIMIT_NOFILE)
    result["address_space_limits"] = resource.getrlimit(resource.RLIMIT_AS)
    if platform.system() == "Darwin":
        cpu = subprocess.run(["sysctl","-n","machdep.cpu.brand_string"], capture_output=True, text=True)
        result["cpu_model"] = cpu.stdout.strip() or "unavailable"
    elif Path("/proc/cpuinfo").exists():
        result["cpu_model"] = next((line.split(":",1)[-1].strip() for line in Path("/proc/cpuinfo").read_text().splitlines()
                                    if line.startswith("model name")), platform.processor())
    if "fastify" in frameworks:
        result["node"] = output(["node","--version"])
        for pkg in ["fastify","pg"]:
            result[pkg] = output(["node","-p",f"require('{pkg}/package.json').version"], cwd=HERE, env=env)
    if "lapis" in frameworks:
        result["lapis"] = output(["luarocks","--lua-version=5.1","show","lapis","--mversion"], env=env)
    return result


def launch(framework, directory, port):
    if framework == "fastify":
        return ["node", HERE/"fastify.cjs"]
    if framework == "luxid":
        init = 'require("benchmarks.release.application"); require("engine.runtime.openresty")'
        handler = 'require("engine.runtime.openresty").serve(require("benchmarks.release.application"))'
    elif framework == "lapis":
        init = ('require("lapis.config")("development", {logging = {requests = false, queries = false, server = false}}); '
                'require("lapis"); require("benchmarks.release.lapis_app")')
        handler = 'require("lapis").serve("benchmarks.release.lapis_app")'
    else:
        init = 'require("cjson")'
        handler = '''if ngx.var.uri == "/issues/1" then
            ngx.print(require("cjson").encode({id=1,title="First issue"}))
        else
            ngx.status=404
            ngx.print('{"error":"Issue not found"}')
        end'''
    return nginx(directory, ROOT, port, init=init, handler=handler)


def preflight(port, workload, env):
    with closing(http.client.HTTPConnection("127.0.0.1", port, timeout=10)) as conn:
        status, body, _ = request(conn, "GET", "/issues/1")
        assert (status,body) == (200,EXPECTED)
        assert request(conn, "GET", "/issues/2")[0] == 404
        if workload == "writes":
            before = int(sql(env,"SELECT count(*) FROM issues"))
            token = env["LUXID_WRITE_TOKEN"]
            assert request(conn,"POST","/issues",{"title":"x"})[0] == 401
            assert request(conn,"POST","/issues",{"title":" "},token)[0] == 422
            status,body,_ = request(conn,"POST","/issues",{"title":"Benchmark issue"},token)
            assert status == 201 and body == {"id":body["id"],"title":"Benchmark issue","status":"open"}
            assert int(sql(env,"SELECT count(*) FROM issues")) == before+1


def measure(args, directory, env, binary):
    env["LUXID_TEST_PORT"] = str(args.port)
    env["LAPIS_ENVIRONMENT"] = "development"
    if args.workload != "public":
        output([ROOT/"bin/luxid","migrate"], cwd=ROOT, env=env)
        env["LUXID_WRITE_TOKEN"] = output(["luajit","-e",
            'local u=require("examples.users.model"):create({name="Benchmark"}); print(require("engine.auth.auth").issue(u.id))'],
            cwd=ROOT, env=env)
        version = sql(env,"SELECT version()") if args.database == "postgres" else sql(env,"SELECT sqlite_version()")
        emit("database", backend=args.database, version=version)
    groups = defaultdict(list)
    failed = False
    for repeat in range(args.repeats):
        order = args.frameworks[repeat % len(args.frameworks):] + args.frameworks[:repeat % len(args.frameworks)]
        for framework in order:
            if framework == "bare" and args.workload == "writes":
                continue
            with server(launch(framework,directory,args.port),ROOT,env,directory,args.port,"/issues/1") as proc:
                for workload in ("public","writes"):
                    if args.workload not in (workload,"both") or (framework == "bare" and workload == "writes"):
                        continue
                    preflight(args.port,workload,env)
                    for level in args.connections:
                        for phase,seconds in (("warmup",args.warmup),("sample",args.seconds)):
                            write = workload == "writes"
                            if write:
                                sql(env,"DELETE FROM issues" if args.database=="sqlite" else "TRUNCATE issues RESTART IDENTITY")
                            url = "/issues" if write else "/issues/1"
                            cmd = [binary,"-url",f"http://127.0.0.1:{args.port}"+url,"-connections",str(level),
                                   "-duration",f"{seconds}s"]
                            result = json.loads(output(cmd + (["-write"] if write else []),env=env))
                            rows = int(sql(env,"SELECT count(*) FROM issues")) if write else None
                            valid = result["errors"] == 0 and result["successes"] > 0 and (not write or rows == result["successes"])
                            failed |= not valid
                            rss = int(output(["ps","-o","rss=","-p",str(proc.pid)]))
                            emit(phase,framework=framework,workload=workload,repeat=repeat+1,worker_rss_kib=rss,
                                 persisted_rows=rows,valid=valid,**result)
                            if phase=="sample":
                                groups[framework,workload,level].append((valid,result))
    medians = {}
    for key, samples in groups.items():
        if len(samples)==args.repeats and all(ok for ok,_ in samples):
            rate = statistics.median(s["requests_per_second"] for _,s in samples)
            latency = statistics.median(s["p99_ms"] for _,s in samples)
            medians[key] = (rate,latency)
            emit("median",framework=key[0],workload=key[1],connections=key[2],requests_per_second=rate,p99_ms=latency)
    for framework in args.frameworks:
        for workload in ("public", "writes"):
            levels = [(rate, level, latency) for (name, work, level), (rate, latency) in medians.items()
                      if (name, work) == (framework, workload)]
            if levels:
                rate, level, latency = max(levels)
                emit("highest_valid_tested", framework=framework, workload=workload, connections=level,
                     requests_per_second=rate, p99_ms=latency)
    for level in args.connections:
        if ("bare","public",level) in medians and ("luxid","public",level) in medians:
            bare, luxid = medians["bare","public",level], medians["luxid","public",level]
            ratio = luxid[0]/bare[0]
            emit("bare_comparison",connections=level,throughput_ratio=ratio,throughput_target_met=ratio>=.9,
                 bare_p99_ms=bare[1],luxid_p99_ms=luxid[1])
    if failed:
        raise SystemExit("At least one batch had errors or mismatched rows; see sample records")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--frameworks",nargs="+",choices=["bare","luxid","lapis","fastify"],default=["bare","luxid"])
    parser.add_argument("--workload",choices=["public","writes","both"],default="both")
    parser.add_argument("--database",choices=["sqlite","postgres"],default="sqlite")
    parser.add_argument("--connections",type=int,nargs="+",default=[1,8,32,128,256])
    parser.add_argument("--seconds",type=int,default=10)
    parser.add_argument("--warmup",type=int,default=3)
    parser.add_argument("--repeats",type=int,default=3)
    parser.add_argument("--port",type=int,default=18085)
    args = parser.parse_args()
    if min(args.connections+[args.seconds,args.warmup,args.repeats])<1:
        parser.error("levels, durations and repeats must be positive")
    if args.workload != "public" and args.database != "postgres" and set(args.frameworks)&{"lapis","fastify"}:
        parser.error("the cross-framework write workload uses PostgreSQL")
    if args.workload == "writes" and args.frameworks == ["bare"]:
        parser.error("bare provides the public JSON baseline")
    prepare_file_descriptors()
    with tempfile.TemporaryDirectory() as temp:
        directory = Path(temp)
        binary = directory/"load"
        run(["go","build","-o",binary,HERE/"load.go"], env={**os.environ,"GOCACHE":os.getenv("GOCACHE",str(directory/"go-cache"))})
        context = nullcontext(os.environ.copy()) if args.workload=="public" else database(args.database,directory)
        with context as env:
            emit("environment",settings=vars(args),**versions(args.frameworks,env))
            measure(args,directory,env,binary)
