-- args 1.1.0: argument parsing for computercraft programs
--   local args = require("args")
--   local spec = { flags = { verbose = "v" }, options = { side = "s" }, defaults = { side = "top" } }
--   local opts = args.parse({ ... }, spec)
--   print(args.usage("myprogram <file>", spec))
local args = {}

local function sorted(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  return keys
end

function args.parse(argv, spec)
  spec = spec or {}
  local flags, options = spec.flags or {}, spec.options or {}
  local short = {}
  for long, s in pairs(flags) do short[s] = { name = long, flag = true } end
  for long, s in pairs(options) do short[s] = { name = long, flag = false } end

  local result = {}
  for name in pairs(flags) do result[name] = false end
  for name, value in pairs(spec.defaults or {}) do result[name] = value end

  local i = 1
  local rest = false
  while i <= #argv do
    local a = argv[i]
    if rest or a == "-" or not a:find("^%-") then
      result[#result + 1] = a
    elseif a == "--" then
      -- everything after -- is positional, even if it starts with a dash
      rest = true
    else
      local long, value = a:match("^%-%-([^=]+)=(.*)$")
      long = long or a:match("^%-%-(.+)$")
      local one = not long and a:match("^%-(%a)$")
      local def
      if long then
        if flags[long] ~= nil then def = { name = long, flag = true }
        elseif options[long] ~= nil then def = { name = long, flag = false } end
      elseif one then
        def = short[one]
      end
      if not def then error("unknown option " .. a, 0) end

      if def.flag then
        if value then error("--" .. long .. " doesn't take a value", 0) end
        result[def.name] = true
      elseif value then
        result[def.name] = value
      else
        i = i + 1
        if argv[i] == nil then error(a .. " needs a value", 0) end
        result[def.name] = argv[i]
      end
    end
    i = i + 1
  end
  return result
end

function args.usage(line, spec)
  spec = spec or {}
  local out = { "usage: " .. line }
  for _, name in ipairs(sorted(spec.flags or {})) do
    out[#out + 1] = ("  -%s, --%s"):format(spec.flags[name], name)
  end
  for _, name in ipairs(sorted(spec.options or {})) do
    local default = spec.defaults and spec.defaults[name]
    out[#out + 1] = ("  -%s, --%s <value>%s"):format(spec.options[name], name, default and ("  (default " .. tostring(default) .. ")") or "")
  end
  return table.concat(out, "\n")
end

return args
