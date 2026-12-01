local t = require("t")
local semver = require("ccpm.semver")

local tests = {}

local function matches(range, version)
  local fn = assert(semver.range(range))
  return fn(version)
end

function tests.parses_versions()
  local v = semver.parse("1.22.3-beta.2")
  t.eq(v.major, 1)
  t.eq(v.minor, 22)
  t.eq(v.patch, 3)
  t.eq(v.pre, "beta.2")
  t.eq(semver.parse("1.2"), nil)
  t.eq(semver.parse("1.2.3-"), nil)
end

function tests.compares_like_semver_says()
  local order = { "1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2", "1.0.0-beta.11", "1.0.0-rc.1", "1.0.0", "1.0.1", "1.1.0", "2.0.0" }
  for i = 1, #order - 1 do
    t.eq(semver.compare(order[i], order[i + 1]), -1, order[i] .. " < " .. order[i + 1])
    t.eq(semver.compare(order[i + 1], order[i]), 1)
  end
  t.eq(semver.compare("1.2.3", "1.2.3"), 0)
end

function tests.caret_ranges()
  t.ok(matches("^1.2.3", "1.2.3"))
  t.ok(matches("^1.2.3", "1.9.0"))
  t.ok(not matches("^1.2.3", "2.0.0"))
  t.ok(not matches("^1.2.3", "1.2.2"))
  t.ok(matches("^0.2.3", "0.2.9"))
  t.ok(not matches("^0.2.3", "0.3.0"))
  t.ok(not matches("^0.0.3", "0.0.4"))
  t.ok(matches("^1", "1.99.0"))
  t.ok(matches("^1.0", "1.4.0"))
end

function tests.tilde_and_partial()
  t.ok(matches("~1.2.3", "1.2.9"))
  t.ok(not matches("~1.2.3", "1.3.0"))
  t.ok(matches("1.2", "1.2.7"))
  t.ok(not matches("1.2", "1.3.0"))
  t.ok(matches("1.x", "1.8.1"))
  t.ok(matches("*", "9.9.9"))
end

function tests.comparators_and_alternatives()
  t.ok(matches(">=1.0.0 <2.0.0", "1.5.0"))
  t.ok(not matches(">=1.0.0 <2.0.0", "2.0.0"))
  t.ok(matches(">= 1.0", "1.0.0"))
  t.ok(matches("1.x || >=3.0.0", "3.1.0"))
  t.ok(not matches("1.x || >=3.0.0", "2.5.0"))
end

function tests.prereleases_only_when_asked()
  t.ok(not matches("^1.0.0", "1.1.0-beta"))
  t.ok(matches("^1.1.0-beta", "1.1.0-beta.2"))
  t.ok(not matches("*", "2.0.0-rc.1"))
end

function tests.bad_ranges()
  t.eq((semver.range("^banana")), nil)
  t.eq((semver.range("1.2.3.4")), nil)
end

function tests.best_and_sort()
  local list = { "1.0.0", "1.4.0", "2.0.0", "1.10.0", "1.11.0-beta" }
  t.eq(semver.best(list, semver.range("^1.0")), "1.10.0")
  t.eq(semver.best(list, semver.range("^3.0")), nil)
  t.same(semver.sort_desc({ "1.0.0", "1.10.0", "1.9.0" }), { "1.10.0", "1.9.0", "1.0.0" })
end

return tests
