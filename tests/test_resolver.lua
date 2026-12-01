local t = require("t")
local resolver = require("ccpm.resolver")

local tests = {}

-- builds an index from { name = { ["1.0.0"] = { dep = "^1.0" } } }
local function index(spec)
  local out = {}
  for name, versions in pairs(spec) do
    out[name] = { versions = {} }
    for v, deps in pairs(versions) do out[name].versions[v] = { deps = deps } end
  end
  return out
end

local function req(name, range) return { name = name, range = range or "*" } end

function tests.newest_that_fits()
  local idx = index({ a = { ["1.0.0"] = {}, ["1.5.0"] = {}, ["2.0.0"] = {} } })
  t.same(resolver.resolve(idx, { req("a", "^1.0") }), { a = "1.5.0" })
  t.same(resolver.resolve(idx, { req("a") }), { a = "2.0.0" })
end

function tests.follows_dependencies()
  local idx = index({
    app = { ["1.0.0"] = { lib = "^2.0", log = "*" } },
    lib = { ["2.0.0"] = { util = "~1.1" }, ["2.3.0"] = { util = "~1.1" }, ["3.0.0"] = {} },
    util = { ["1.0.0"] = {}, ["1.1.0"] = {}, ["1.1.4"] = {}, ["1.2.0"] = {} },
    log = { ["0.1.0"] = {} },
  })
  t.same(resolver.resolve(idx, { req("app") }), { app = "1.0.0", lib = "2.3.0", util = "1.1.4", log = "0.1.0" })
end

function tests.backtracks_when_newest_conflicts()
  -- newest b needs c 2.x, but a needs c 1.x, so it has to fall back to b 1.0.0
  local idx = index({
    a = { ["1.0.0"] = { b = "*", c = "^1.0" } },
    b = { ["1.0.0"] = { c = "^1.0" }, ["2.0.0"] = { c = "^2.0" } },
    c = { ["1.0.0"] = {}, ["2.0.0"] = {} },
  })
  t.same(resolver.resolve(idx, { req("a") }), { a = "1.0.0", b = "1.0.0", c = "1.0.0" })
end

function tests.backtracks_more_than_one_level()
  local idx = index({
    root = { ["1.0.0"] = { x = "*", y = "*" } },
    x = { ["3.0.0"] = { z = "^3.0" }, ["2.0.0"] = { z = "^2.0" }, ["1.0.0"] = { z = "^1.0" } },
    y = { ["1.0.0"] = { z = "<2.0.0" } },
    z = { ["1.0.0"] = {}, ["2.0.0"] = {}, ["3.0.0"] = {} },
  })
  t.same(resolver.resolve(idx, { req("root") }), { root = "1.0.0", x = "1.0.0", y = "1.0.0", z = "1.0.0" })
end

function tests.explains_impossible_combinations()
  local idx = index({
    a = { ["1.0.0"] = { c = "^1.0" } },
    b = { ["1.0.0"] = { c = "^2.0" } },
    c = { ["1.0.0"] = {}, ["2.0.0"] = {} },
  })
  local result, err = resolver.resolve(idx, { req("a"), req("b") })
  t.eq(result, nil)
  t.contains(err, "no versions fit together")
  t.contains(err, "c (")
end

function tests.unknown_package()
  local _, err = resolver.resolve(index({}), { req("nope") })
  t.contains(err, "no package called nope")
end

function tests.installed_versions_stay()
  local idx = index({
    a = { ["1.0.0"] = { lib = "*" } },
    lib = { ["1.0.0"] = {}, ["1.2.0"] = {} },
  })
  t.same(resolver.resolve(idx, { req("a") }, { lib = "1.0.0" }), { a = "1.0.0", lib = "1.0.0" })
end

function tests.new_package_cant_break_installed_one()
  local idx = index({
    old = { ["1.0.0"] = { lib = "^1.0" } },
    new = { ["1.0.0"] = { lib = "^2.0" } },
    lib = { ["1.0.0"] = {}, ["2.0.0"] = {} },
  })
  local result, err = resolver.resolve(idx, { req("new") }, { old = "1.0.0", lib = "1.0.0" })
  t.eq(result, nil)
  t.contains(err, "lib")
end

function tests.dependency_cycles_dont_hang()
  local idx = index({
    a = { ["1.0.0"] = { b = "*" } },
    b = { ["1.0.0"] = { a = "*" } },
  })
  t.same(resolver.resolve(idx, { req("a") }), { a = "1.0.0", b = "1.0.0" })
end

return tests
