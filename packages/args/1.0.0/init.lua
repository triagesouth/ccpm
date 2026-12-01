-- args 1.0.0: argument parsing for computercraft programs
--   local args = require("args")
--   local opts = args.parse({ ... }, { flags = { verbose = "v" }, options = { side = "s" } })
--   opts.verbose, opts.side, opts[1], opts[2] ...
local args = {}

function args.parse(argv, spec)
  spec = spec or {}
  local flags, options = spec.flags or {}, spec.options or {}
  local short = {}
  for long, s in pairs(flags) do short[s] = { name = long, flag = true } end
  for long, s in pairs(options) do short[s] = { name = long, flag = false } end

  local result = {}
  for name in pairs(flags) do result[name] = false end

  local i = 1
  while i <= #argv do
    local a = argv[i]
    local long = a:match("^%-%-(.+)$")
    local one = not long and a:match("^%-(%a)$")
    local def
    if long then
      if flags[long] ~= nil then def = { name = long, flag = true }
      elseif options[long] ~= nil then def = { name = long, flag = false } end
    elseif one then
      def = short[one]
    end

    if long or one then
      if not def then error("unknown option " .. a, 0) end
      if def.flag then
        result[def.name] = true
      else
        i = i + 1
        if argv[i] == nil then error(a .. " needs a value", 0) end
        result[def.name] = argv[i]
      end
    else
      result[#result + 1] = a
    end
    i = i + 1
  end
  return result
end

return args
