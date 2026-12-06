local json = require("cjson")
local Host = require("benchmarks.release.host")
local Support = require("benchmarks.support")
local binary = Support.load_binary()
local root = Support.root
local seconds = arg[1] or 30
local warmup = arg[2] or 5

Support.temp(function(prefix)
    Support.run({ "mkdir", prefix .. "/logs" })
    Support.run({ "ln", "-s", root, prefix .. "/source" })
    local port = assert(Support.free_port())
    local config = Support.read(root .. "/benchmarks/nginx.conf")
        :gsub("127%.0%.0%.1:18080", "127.0.0.1:" .. port)
    Support.write(prefix .. "/nginx.conf", config)
    Host.server({ "openresty", "-e", "stderr", "-p", prefix .. "/", "-c", "nginx.conf",
        "-g", "daemon off; master_process off;" }, root, prefix, port, "/bare", function(pid)
        for _, path in ipairs({ "/bare", "/issues/1" }) do
            local status, body = Host.request(port, "GET", path)
            assert(status == 200 and Host.equal(body, { id = 1, title = "First issue" }))
            print(("GET %s (%ss warm-up, %ss sample)"):format(path, warmup, seconds))
            local function load(duration)
                local result = json.decode(Support.run({ binary, "--url", "http://127.0.0.1:" .. port .. path,
                    "--connections", 32, "--duration", duration }))
                assert(result.errors == 0 and result.successes > 0, json.encode(result))
                return result
            end
            load(warmup)
            local result = load(seconds)
            result.worker_rss_kib = assert(tonumber(Support.run({ "ps", "-o", "rss=", "-p", pid })))
            print(json.encode(result))
        end
    end)
end)
