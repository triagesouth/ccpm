-- runs real ccpm commands against the fake computer and a made-up package list
local t = require("t")
local fake = require("fake_platform")
local cli = require("ccpm.cli")
local json = require("ccpm.json")
local checksum = require("ccpm.checksum")

local tests = {}
local URL = "https://test/index.json"

-- packages: { name = { ["1.0.0"] = { deps = {...}, bin = {...}, files = { path = content } } } }
local function setup(packages)
  local urls = {}
  local index = { packages = {} }
  for name, versions in pairs(packages) do
    local pkg = { description = name .. " package", versions = {} }
    for v, spec in pairs(versions) do
      local files = {}
      for path, body in pairs(spec.files or { ["init.lua"] = name .. " " .. v }) do
        local url = ("https://test/%s/%s/%s"):format(name, v, path)
        urls[url] = body
        files[#files + 1] = { path = path, url = url, size = #body, adler32 = checksum.adler32(body) }
      end
      pkg.versions[v] = { deps = spec.deps, bin = spec.bin, files = files }
    end
    index.packages[name] = pkg
  end
  urls[URL] = json.encode(index)
  local p = fake.new(urls)
  p.registry_url = URL
  return p, index
end

local function run(p, ...)
  p.lines, p.errors = {}, {}
  return cli.main(p, { ... })
end

local BASIC = {
  args = { ["1.0.0"] = {}, ["1.1.0"] = {} },
  log = { ["1.0.0"] = {} },
  chestview = {
    ["1.0.0"] = { deps = { args = "^1.0" }, bin = { chestview = "main.lua" }, files = { ["main.lua"] = "print('chest')" } },
  },
}

function tests.update_then_search()
  local p = setup(BASIC)
  t.eq(run(p, "search"), 1, "search before update")
  t.contains(p.error_output(), "ccpm update")

  t.eq(run(p, "update"), 0)
  t.contains(p.output(), "3 packages")
  t.eq(run(p, "search", "chest"), 0)
  t.contains(p.output(), "chestview 1.0.0")
end

function tests.install_with_dependencies_and_bin()
  local p = setup(BASIC)
  run(p, "update")
  t.eq(run(p, "install", "chestview", "-y"), 0)

  t.eq(p.files["/lib/chestview/main.lua"], "print('chest')")
  t.eq(p.files["/lib/args/init.lua"], "args 1.1.0")
  t.contains(p.files["/bin/chestview.lua"], 'shell.execute("/lib/chestview/main.lua", ...)')

  local state = json.decode(p.files["/.ccpm/state.json"])
  t.eq(state.packages.chestview.explicit, true)
  t.eq(state.packages.args.explicit, false)
end

function tests.install_a_range()
  local p = setup(BASIC)
  run(p, "update")
  t.eq(run(p, "install", "args@~1.0.0", "-y"), 0)
  t.eq(p.files["/lib/args/init.lua"], "args 1.0.0")
  t.eq(run(p, "install", "args@~1.0.0", "-y"), 0)
  t.contains(p.output(), "already installed")
end

function tests.saying_no_installs_nothing()
  local p = setup(BASIC)
  run(p, "update")
  p.answers = { "n" }
  t.eq(run(p, "install", "log"), 0)
  t.eq(p.files["/lib/log/init.lua"], nil)
end

function tests.damaged_download_is_refused()
  local p = setup(BASIC)
  run(p, "update")
  p.urls["https://test/log/1.0.0/init.lua"] = "log 1.0.X"
  t.eq(run(p, "install", "log", "-y"), 1)
  t.contains(p.error_output(), "damaged")
  t.eq(p.files["/lib/log/init.lua"], nil)
end

function tests.failed_download_keeps_old_version()
  local p = setup(BASIC)
  run(p, "update")
  run(p, "install", "args@1.0.0", "-y")
  p.urls["https://test/args/1.1.0/init.lua"] = nil
  -- the newer one can't be downloaded, so upgrade fails and 1.0.0 has to stay intact
  local state = json.decode(p.files["/.ccpm/state.json"])
  state.packages.args.range = "*"
  p.files["/.ccpm/state.json"] = json.encode(state)
  t.eq(run(p, "upgrade", "-y"), 1)
  t.eq(p.files["/lib/args/init.lua"], "args 1.0.0")
end

function tests.upgrade_respects_the_range_you_asked_for()
  local p = setup({ lib = { ["1.0.0"] = {}, ["1.2.0"] = {}, ["2.0.0"] = {} } })
  run(p, "update")
  run(p, "install", "lib@^1.0", "-y")
  t.eq(p.files["/lib/lib/init.lua"], "lib 1.2.0")
  t.eq(run(p, "upgrade", "-y"), 0)
  t.contains(p.output(), "up to date")
end

function tests.upgrade_moves_dependencies_along()
  local p = setup(BASIC)
  run(p, "update")
  run(p, "install", "args@1.0.0", "-y")
  run(p, "install", "chestview", "-y")
  t.eq(p.files["/lib/args/init.lua"], "args 1.0.0", "installed args stays put")

  local state = json.decode(p.files["/.ccpm/state.json"])
  state.packages.args.range = "*"
  p.files["/.ccpm/state.json"] = json.encode(state)
  t.eq(run(p, "upgrade", "-y"), 0)
  t.eq(p.files["/lib/args/init.lua"], "args 1.1.0")
  t.contains(p.output(), "(was 1.0.0)")
end

function tests.remove_protects_dependencies_and_cleans_orphans()
  local p = setup(BASIC)
  run(p, "update")
  run(p, "install", "chestview", "-y")

  t.eq(run(p, "remove", "args", "-y"), 1)
  t.contains(p.error_output(), "needed by chestview")

  t.eq(run(p, "remove", "chestview", "-y"), 0)
  t.contains(p.output(), "removed args (nothing needs it anymore)")
  t.eq(p.files["/lib/args/init.lua"], nil)
  t.eq(p.files["/bin/chestview.lua"], nil)
  t.same(json.decode(p.files["/.ccpm/state.json"]).packages, {})
end

function tests.bad_file_paths_are_rejected()
  local p = setup({ evil = { ["1.0.0"] = { files = { ["../../startup.lua"] = "shell.run('rm /')" } } } })
  run(p, "update")
  t.eq(run(p, "install", "evil", "-y"), 1)
  t.contains(p.error_output(), "bad path")
  t.eq(p.files["/startup.lua"], nil)
end

function tests.usage_errors()
  local p = setup(BASIC)
  t.eq(run(p), 2)
  t.eq(run(p, "frobnicate"), 2)
  t.eq(run(p, "list", "--wat"), 2)
  t.eq(run(p, "--version"), 0)
  t.contains(p.output(), "ccpm 0.1.0")
end

return tests
