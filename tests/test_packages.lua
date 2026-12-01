-- tests for the packages in the registry, they run with fake computercraft apis where needed
local t = require("t")

local tests = {}

local function load_pkg(path)
  return dofile(path)
end

function tests.args_1_0_parses_flags_and_options()
  local args = load_pkg("packages/args/1.0.0/init.lua")
  local r = args.parse({ "-v", "file.txt", "--side", "left" }, { flags = { verbose = "v" }, options = { side = "s" } })
  t.eq(r.verbose, true)
  t.eq(r.side, "left")
  t.eq(r[1], "file.txt")
  t.fails(function() args.parse({ "--nope" }, {}) end, "unknown option")
  t.fails(function() args.parse({ "-s" }, { options = { side = "s" } }) end, "needs a value")
end

function tests.args_1_1_adds_defaults_equals_and_double_dash()
  local args = load_pkg("packages/args/1.1.0/init.lua")
  local spec = { flags = { verbose = "v" }, options = { side = "s" }, defaults = { side = "top" } }
  local r = args.parse({ "--side=back", "--", "-v" }, spec)
  t.eq(r.side, "back")
  t.eq(r.verbose, false)
  t.eq(r[1], "-v")
  t.eq(args.parse({}, spec).side, "top")
  t.contains(args.usage("prog <x>", spec), "--side <value>  (default top)")
end

function tests.chestview_adds_up_stacks()
  local printed, tabulated = {}, nil
  local chest = {
    list = function()
      return {
        [1] = { name = "minecraft:iron_ingot", count = 64 },
        [2] = { name = "minecraft:iron_ingot", count = 10 },
        [5] = { name = "minecraft:dirt", count = 3 },
      }
    end,
    size = function() return 27 end,
    getItemDetail = function(slot)
      return ({ [1] = { displayName = "Iron Ingot" }, [5] = { displayName = "Dirt" } })[slot]
    end,
  }
  local env = setmetatable({
    peripheral = { find = function(kind) return kind == "inventory" and chest or nil end, wrap = function() return nil end },
    textutils = { pagedTabulate = function(...) tabulated = { ... } end },
    colours = { yellow = 1, white = 2 },
    print = function(s) printed[#printed + 1] = s end,
    printError = function(s) printed[#printed + 1] = s end,
    require = function(name)
      assert(name == "args")
      return load_pkg("packages/args/1.1.0/init.lua")
    end,
  }, { __index = _G })

  local f = io.open("packages/chestview/1.0.0/chestview.lua", "rb")
  local chunk = assert(load(f:read("*a"), "=chestview", "t", env))
  f:close()
  chunk()

  -- colour, headers, colour, then one row per item, biggest first
  t.same(tabulated[4], { "Iron Ingot", "74" })
  t.same(tabulated[5], { "Dirt", "3" })
  t.eq(printed[#printed], "77 items, 2 kinds, 3 of 27 slots used")
end

return tests
