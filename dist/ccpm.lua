-- ccpm 0.1.0, https://github.com/triagesouth/ccpm
-- built from src/ by build.lua, edit those files instead
local modules, loaded = {}, {}
local function require(name)
  if loaded[name] == nil then
    local load = modules[name]
    if not load then error("module not found: " .. name, 2) end
    loaded[name] = load(name)
  end
  return loaded[name]
end

modules["ccpm.json"] = function(...)
-- small json encoder/decoder, works on lua 5.2+ and inside computercraft
local json = {}

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return true, n
end

local function encode(v, indent, depth)
  local t = type(v)
  if v == nil or v == json.null then return "null" end
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then error("can't encode " .. tostring(v)) end
    if v % 1 == 0 and v > -1e15 and v < 1e15 then return string.format("%d", v) end
    return string.format("%.14g", v)
  end
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      return escapes[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
  end
  if t ~= "table" then error("can't encode a " .. t) end

  local nl, pad, pad_in = "", "", ""
  if indent then
    nl = "\n"
    pad = string.rep(indent, depth)
    pad_in = string.rep(indent, depth + 1)
  end
  local sep = indent and ": " or ":"

  local arr, n = is_array(v)
  if arr then
    if n == 0 then return "[]" end
    local parts = {}
    for i = 1, n do parts[i] = pad_in .. encode(v[i], indent, depth + 1) end
    return "[" .. nl .. table.concat(parts, "," .. nl) .. nl .. pad .. "]"
  end

  -- sorted keys so the output is the same every time
  local keys = {}
  for k in pairs(v) do
    if type(k) ~= "string" then error("object keys have to be strings") end
    keys[#keys + 1] = k
  end
  if #keys == 0 then return "{}" end
  table.sort(keys)
  local parts = {}
  for i, k in ipairs(keys) do
    parts[i] = pad_in .. encode(k) .. sep .. encode(v[k], indent, depth + 1)
  end
  return "{" .. nl .. table.concat(parts, "," .. nl) .. nl .. pad .. "}"
end

function json.encode(v, pretty)
  return encode(v, pretty and "  " or nil, 0)
end

-- decoding

json.null = setmetatable({}, { __tostring = function() return "null" end })

local function fail(str, pos, msg)
  local line = 1
  for _ in str:sub(1, pos):gmatch("\n") do line = line + 1 end
  error(("json: %s at line %d"):format(msg, line), 0)
end

local function skip(str, pos)
  return str:find("[^ \t\r\n]", pos) or #str + 1
end

local decode_value

local function decode_string(str, pos)
  local out, i = {}, pos + 1
  while true do
    local c = str:sub(i, i)
    if c == "" then fail(str, pos, "unterminated string") end
    if c == '"' then return table.concat(out), i + 1 end
    if c == "\\" then
      local e = str:sub(i + 1, i + 1)
      local simple = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
      if simple[e] then
        out[#out + 1] = simple[e]
        i = i + 2
      elseif e == "u" then
        local hex = str:sub(i + 2, i + 5)
        local code = tonumber(hex, 16)
        if not code or #hex < 4 then fail(str, i, "bad \\u escape") end
        -- utf-8 encode, surrogate pairs are rare enough in package files to skip
        if code < 0x80 then
          out[#out + 1] = string.char(code)
        elseif code < 0x800 then
          out[#out + 1] = string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)
        else
          out[#out + 1] = string.char(0xE0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
        end
        i = i + 6
      else
        fail(str, i, "bad escape \\" .. e)
      end
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
end

local function decode_number(str, pos)
  local num = str:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
  local n = num and tonumber(num)
  if not n then fail(str, pos, "bad number") end
  return n, pos + #num
end

local literals = { ["true"] = true, ["false"] = false, ["null"] = json.null }

function decode_value(str, pos)
  pos = skip(str, pos)
  local c = str:sub(pos, pos)
  if c == "{" then
    local obj = {}
    pos = skip(str, pos + 1)
    if str:sub(pos, pos) == "}" then return obj, pos + 1 end
    while true do
      if str:sub(pos, pos) ~= '"' then fail(str, pos, "expected a key") end
      local key
      key, pos = decode_string(str, pos)
      pos = skip(str, pos)
      if str:sub(pos, pos) ~= ":" then fail(str, pos, "expected ':'") end
      obj[key], pos = decode_value(str, pos + 1)
      pos = skip(str, pos)
      local d = str:sub(pos, pos)
      if d == "}" then return obj, pos + 1 end
      if d == "" then fail(str, pos, "unexpected end") end
      if d ~= "," then fail(str, pos, "expected ',' or '}'") end
      pos = skip(str, pos + 1)
    end
  elseif c == "[" then
    local arr = {}
    pos = skip(str, pos + 1)
    if str:sub(pos, pos) == "]" then return arr, pos + 1 end
    while true do
      arr[#arr + 1], pos = decode_value(str, pos)
      pos = skip(str, pos)
      local d = str:sub(pos, pos)
      if d == "]" then return arr, pos + 1 end
      if d == "" then fail(str, pos, "unexpected end") end
      if d ~= "," then fail(str, pos, "expected ',' or ']'") end
      pos = pos + 1
    end
  elseif c == '"' then
    return decode_string(str, pos)
  elseif c == "-" or c:match("%d") then
    return decode_number(str, pos)
  else
    for word, value in pairs(literals) do
      if str:sub(pos, pos + #word - 1) == word then return value, pos + #word end
    end
    fail(str, pos, c == "" and "unexpected end" or "unexpected '" .. c .. "'")
  end
end

function json.decode(str)
  if type(str) ~= "string" then error("json.decode needs a string", 2) end
  local value, pos = decode_value(str, 1)
  pos = skip(str, pos)
  if pos <= #str then fail(str, pos, "trailing data") end
  return value
end

return json

end

modules["ccpm.semver"] = function(...)
-- versions like 1.2.3 or 1.2.3-beta.1 and ranges like ^1.2, ~1.2.3, >=1.0 <2.0, 1.x || 2.x
local semver = {}

function semver.parse(s)
  if type(s) ~= "string" then return nil, "not a version" end
  local major, minor, patch, rest = s:match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
  if not major then return nil, "bad version " .. s end
  local pre
  if rest ~= "" then
    pre = rest:match("^%-([%w%.%-]+)$")
    if not pre then return nil, "bad version " .. s end
  end
  return { major = tonumber(major), minor = tonumber(minor), patch = tonumber(patch), pre = pre }
end

function semver.tostring(v)
  return v.major .. "." .. v.minor .. "." .. v.patch .. (v.pre and ("-" .. v.pre) or "")
end

local function split(s, sep)
  local out = {}
  for part in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = part end
  return out
end

-- prerelease parts: numbers compare as numbers and sort before words
local function compare_pre(a, b)
  if a == b then return 0 end
  if not a then return 1 end -- 1.0.0 is newer than 1.0.0-beta
  if not b then return -1 end
  local pa, pb = split(a, "."), split(b, ".")
  for i = 1, math.max(#pa, #pb) do
    local x, y = pa[i], pb[i]
    if x == nil then return -1 end
    if y == nil then return 1 end
    local nx, ny = tonumber(x), tonumber(y)
    if nx and ny then
      if nx ~= ny then return nx < ny and -1 or 1 end
    elseif nx then
      return -1
    elseif ny then
      return 1
    elseif x ~= y then
      return x < y and -1 or 1
    end
  end
  return 0
end

function semver.compare(a, b)
  if type(a) == "string" then a = assert(semver.parse(a)) end
  if type(b) == "string" then b = assert(semver.parse(b)) end
  for _, k in ipairs({ "major", "minor", "patch" }) do
    if a[k] ~= b[k] then return a[k] < b[k] and -1 or 1 end
  end
  return compare_pre(a.pre, b.pre)
end

-- "1", "1.2", "1.x" fill the missing parts with 0, returns how many parts were given
local function partial(s)
  s = s:gsub("^v", "")
  if s:find("%-") then
    local v = semver.parse(s)
    if not v then return nil end
    return v, 3
  end
  local parts = {}
  for p in s:gmatch("[^%.]+") do
    if p == "x" or p == "X" or p == "*" then break end
    parts[#parts + 1] = p
  end
  if #parts > 3 then return nil end
  for i = 1, #parts do
    if not parts[i]:match("^%d+$") then return nil end
  end
  return { major = tonumber(parts[1] or 0), minor = tonumber(parts[2] or 0), patch = tonumber(parts[3] or 0) }, #parts
end

local function bump(v, part)
  if part == "major" then return { major = v.major + 1, minor = 0, patch = 0, pre = "0" } end
  if part == "minor" then return { major = v.major, minor = v.minor + 1, patch = 0, pre = "0" } end
  return { major = v.major, minor = v.minor, patch = v.patch + 1, pre = "0" }
end

-- one comparator like ">=1.2" or "^1.2.3" -> list of {op, version}
local function comparators(token)
  local op, rest = token:match("^([<>=~^]*)(.+)$")
  local v, given = partial(rest or "")
  if not v then return nil, "bad range " .. token end

  if op == "^" then
    local upper
    if v.major > 0 or given == 1 then upper = bump(v, "major")
    elseif v.minor > 0 or given == 2 then upper = bump(v, "minor")
    else upper = bump(v, "patch") end
    return { { ">=", v }, { "<", upper } }
  elseif op == "~" then
    return { { ">=", v }, { "<", given == 1 and bump(v, "major") or bump(v, "minor") } }
  elseif op == "" or op == "=" then
    if given == 3 then return { { "=", v } } end
    if given == 0 then return {} end
    return { { ">=", v }, { "<", given == 1 and bump(v, "major") or bump(v, "minor") } }
  elseif op == ">" or op == ">=" or op == "<" or op == "<=" then
    return { { op, v } }
  end
  return nil, "bad range " .. token
end

local function test(op, cmp)
  if op == "=" then return cmp == 0 end
  if op == ">" then return cmp > 0 end
  if op == ">=" then return cmp >= 0 end
  if op == "<" then return cmp < 0 end
  return cmp <= 0
end

-- returns a function(version) -> bool
function semver.range(expr)
  expr = (expr or "*"):gsub("^%s+", ""):gsub("%s+$", "")
  local alternatives = {}
  for _, alt in ipairs(split(expr, "||")) do
    local all = {}
    alt = alt:gsub("([<>=]+)%s+", "%1") -- ">= 1.0" -> ">=1.0"
    for token in alt:gmatch("%S+") do
      if token ~= "*" and token ~= "x" then
        local list, err = comparators(token)
        if not list then return nil, err end
        for _, c in ipairs(list) do all[#all + 1] = c end
      end
    end
    alternatives[#alternatives + 1] = all
  end
  local wants_pre = expr:find("%d%-") ~= nil

  return function(version)
    local v = type(version) == "string" and semver.parse(version) or version
    if not v then return false end
    -- prereleases only count if the range asks for them
    if v.pre and not wants_pre then return false end
    for _, all in ipairs(alternatives) do
      local ok = true
      for _, c in ipairs(all) do
        if not test(c[1], semver.compare(v, c[2])) then ok = false break end
      end
      if ok then return true end
    end
    return false
  end
end

-- highest version in a list that matches the range
function semver.best(versions, range_fn)
  local best
  for _, s in ipairs(versions) do
    local v = semver.parse(s)
    if v and range_fn(v) and (not best or semver.compare(v, best) > 0) then best = v end
  end
  return best and semver.tostring(best)
end

-- newest first
function semver.sort_desc(versions)
  local list = {}
  for _, s in ipairs(versions) do if semver.parse(s) then list[#list + 1] = s end end
  table.sort(list, function(a, b) return semver.compare(a, b) > 0 end)
  return list
end

return semver

end

modules["ccpm.checksum"] = function(...)
-- adler-32, only needs + and %, so it runs on every lua without bit operations.
-- it's for catching broken downloads, not for security
local checksum = {}

function checksum.adler32(s)
  local a, b = 1, 0
  local MOD = 65521
  -- add up in blocks so the sums stay small, then take the modulo once per block
  local i, n = 1, #s
  while i <= n do
    local last = math.min(i + 3799, n)
    for j = i, last do
      a = a + s:byte(j)
      b = b + a
    end
    a = a % MOD
    b = b % MOD
    i = last + 1
  end
  return string.format("%08x", b * 65536 + a)
end

return checksum

end

modules["ccpm.resolver"] = function(...)
-- picks a version for every package so that all version ranges are happy.
-- tries the newest version first and backtracks when a choice leads to a conflict.
local semver = require("ccpm.semver")

local resolver = {}

-- index:     { [name] = { versions = { ["1.0.0"] = { deps = { other = "^1.0" } } } } }
-- requests:  list of { name = "x", range = "^1.0", from = "you" }
-- fixed:     { [name] = "1.2.0" } versions that must stay as they are (already installed)
-- returns:   { [name] = "1.2.0" } or nil, error message
function resolver.resolve(index, requests, fixed)
  fixed = fixed or {}
  local chosen = {}
  local constraints = {} -- name -> list of { range = fn, text = "^1.0", from = "pkg@1.0.0" }
  local order = {}        -- names in the order we have to decide them
  local steps = 0
  local last_conflict

  local function add_constraint(name, text, from)
    local fn, err = semver.range(text)
    if not fn then error(("%s asks for %s %s: %s"):format(from, name, text, err), 0) end
    constraints[name] = constraints[name] or {}
    table.insert(constraints[name], { range = fn, text = text, from = from })
    return fn
  end

  local function describe(name)
    local parts = {}
    for _, c in ipairs(constraints[name] or {}) do parts[#parts + 1] = c.from .. " wants " .. c.text end
    return name .. " (" .. table.concat(parts, ", ") .. ")"
  end

  local function candidates(name)
    local pkg = index[name]
    if not pkg then return nil, "there is no package called " .. name end
    local list = {}
    local versions = {}
    for v in pairs(pkg.versions or {}) do versions[#versions + 1] = v end
    for _, v in ipairs(semver.sort_desc(versions)) do
      if not fixed[name] or fixed[name] == v then
        local ok = true
        for _, c in ipairs(constraints[name] or {}) do
          if not c.range(v) then ok = false break end
        end
        if ok then list[#list + 1] = v end
      end
    end
    return list
  end

  local function solve(i)
    steps = steps + 1
    if steps > 20000 then error("gave up, the dependencies are too tangled", 0) end
    local name = order[i]
    if not name then return true end
    if chosen[name] then return solve(i + 1) end

    local list, err = candidates(name)
    if not list then error(err, 0) end
    if #list == 0 then
      last_conflict = describe(name)
      return false
    end

    for _, version in ipairs(list) do
      -- remember the state to undo it if this version doesn't work out
      local saved_order = #order
      local added = {}
      chosen[name] = version
      local ok = true
      local deps = index[name].versions[version].deps or {}
      local dep_names = {}
      for dep in pairs(deps) do dep_names[#dep_names + 1] = dep end
      table.sort(dep_names)
      for _, dep in ipairs(dep_names) do
        local fn = add_constraint(dep, deps[dep], name .. "@" .. version)
        added[#added + 1] = dep
        if chosen[dep] and not fn(chosen[dep]) then
          ok = false
          last_conflict = describe(dep)
          break
        end
        if not chosen[dep] then order[#order + 1] = dep end
      end

      if ok and solve(i + 1) then return true end

      chosen[name] = nil
      for j = #added, 1, -1 do table.remove(constraints[added[j]]) end
      for j = #order, saved_order + 1, -1 do order[j] = nil end
    end
    return false
  end

  for _, r in ipairs(requests) do
    add_constraint(r.name, r.range or "*", r.from or "you")
    order[#order + 1] = r.name
  end
  -- installed packages keep their own deps, so they go through the solver too
  local fixed_names = {}
  for name in pairs(fixed) do fixed_names[#fixed_names + 1] = name end
  table.sort(fixed_names)
  for _, name in ipairs(fixed_names) do
    if index[name] and index[name].versions[fixed[name]] and not constraints[name] then
      order[#order + 1] = name
    end
  end

  local ok, result = pcall(solve, 1)
  if not ok then return nil, result end
  if not result then return nil, "no versions fit together: " .. (last_conflict or "unknown conflict") end
  return chosen
end

return resolver

end

modules["ccpm.registry"] = function(...)
-- the package list: downloaded once with "ccpm update" and cached on the computer
local json = require("ccpm.json")
local semver = require("ccpm.semver")

local registry = {}

registry.DEFAULT_URL = "https://raw.githubusercontent.com/triagesouth/ccpm/main/registry/index.json"
registry.CACHE = "/.ccpm/index.json"

local function check(index)
  if type(index) ~= "table" or type(index.packages) ~= "table" then
    return nil, "the package list has no packages in it"
  end
  for name, pkg in pairs(index.packages) do
    if type(pkg.versions) ~= "table" then return nil, name .. " has no versions" end
    for v, entry in pairs(pkg.versions) do
      if not semver.parse(v) then return nil, name .. " has a bad version " .. v end
      if type(entry.files) ~= "table" or #entry.files == 0 then return nil, name .. "@" .. v .. " has no files" end
    end
  end
  return index
end

function registry.fetch(platform, url)
  local body, err = platform.get(url or registry.DEFAULT_URL)
  if not body then return nil, "couldn't download the package list: " .. tostring(err) end
  local ok, index = pcall(json.decode, body)
  if not ok then return nil, "the package list is broken: " .. tostring(index) end
  local good, cerr = check(index)
  if not good then return nil, cerr end
  platform.write(registry.CACHE, body)
  return index
end

function registry.load(platform)
  local body = platform.read(registry.CACHE)
  if not body then return nil, "no package list yet, run: ccpm update" end
  local ok, index = pcall(json.decode, body)
  if not ok then return nil, "the cached package list is broken, run: ccpm update" end
  return check(index)
end

function registry.latest(pkg)
  local versions = {}
  for v in pairs(pkg.versions) do versions[#versions + 1] = v end
  -- newest stable one, or the newest prerelease if that's all there is
  local sorted = semver.sort_desc(versions)
  for _, v in ipairs(sorted) do
    if not semver.parse(v).pre then return v end
  end
  return sorted[1]
end

function registry.search(index, query)
  query = (query or ""):lower()
  local out = {}
  for name, pkg in pairs(index.packages) do
    local text = (name .. " " .. (pkg.description or "")):lower()
    if query == "" or text:find(query, 1, true) then
      out[#out + 1] = { name = name, description = pkg.description or "", latest = registry.latest(pkg) }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

return registry

end

modules["ccpm.installer"] = function(...)
-- puts package files on disk and remembers what went where
local json = require("ccpm.json")
local checksum = require("ccpm.checksum")

local installer = {}

installer.STATE = "/.ccpm/state.json"
installer.LIB = "/lib/"
installer.BIN = "/bin/"

function installer.load_state(platform)
  local body = platform.read(installer.STATE)
  if not body then return { packages = {} } end
  local ok, state = pcall(json.decode, body)
  if not ok or type(state) ~= "table" or type(state.packages) ~= "table" then
    error("/.ccpm/state.json is broken, delete it and reinstall your packages", 0)
  end
  return state
end

function installer.save_state(platform, state)
  platform.write(installer.STATE, json.encode(state, true))
end

-- bin entries get a tiny program in /bin that runs the real file from /lib
local function bin_stub(target)
  return ("-- made by ccpm, runs %s\nreturn shell.execute(%q, ...)\n"):format(target, target)
end

local function safe_path(path)
  -- no "..", no absolute paths, nothing that escapes the package folder
  return type(path) == "string" and path ~= "" and not path:find("%.%.") and not path:find("^/") and not path:find("\\")
end

-- downloads everything first, so a failed download leaves the old version untouched
local function fetch_files(platform, name, version, entry)
  local files = {}
  for _, f in ipairs(entry.files) do
    if not safe_path(f.path) then error(name .. " has a file with a bad path: " .. tostring(f.path), 0) end
    local body, err = platform.get(f.url)
    if not body then error(("couldn't download %s for %s@%s: %s"):format(f.path, name, version, tostring(err)), 0) end
    if f.size and #body ~= f.size then
      error(("%s from %s@%s has the wrong size (%d instead of %d)"):format(f.path, name, version, #body, f.size), 0)
    end
    if f.adler32 and checksum.adler32(body) ~= f.adler32 then
      error(("%s from %s@%s is damaged (checksum doesn't match)"):format(f.path, name, version), 0)
    end
    files[#files + 1] = { path = f.path, body = body }
  end
  return files
end

local function delete_files(platform, record)
  for _, p in ipairs(record.files or {}) do platform.delete(p) end
  for _, p in ipairs(record.bins or {}) do platform.delete(p) end
end

-- plan: { { name = "x", version = "1.0.0" }, ... }
function installer.apply(platform, index, state, plan, explicit)
  for _, step in ipairs(plan) do
    local name, version = step.name, step.version
    local entry = index.packages[name].versions[version]
    local files = fetch_files(platform, name, version, entry)

    local old = state.packages[name]
    if old then delete_files(platform, old) end

    local record = {
      version = version,
      explicit = explicit[name] or (old and old.explicit) or false,
      range = (explicit[name] and step.range) or (old and old.range) or nil,
      deps = entry.deps or {},
      files = {},
      bins = {},
    }
    for _, f in ipairs(files) do
      local target = installer.LIB .. name .. "/" .. f.path
      platform.write(target, f.body)
      record.files[#record.files + 1] = target
    end
    for cmd, file in pairs(entry.bin or {}) do
      local target = installer.BIN .. cmd .. ".lua"
      platform.write(target, bin_stub(installer.LIB .. name .. "/" .. file))
      record.bins[#record.bins + 1] = target
    end
    table.sort(record.bins)
    state.packages[name] = record
    -- save after every package, so a crash halfway leaves a correct state file
    installer.save_state(platform, state)
  end
end

-- who needs this package?
function installer.dependents(state, name)
  local out = {}
  for other, rec in pairs(state.packages) do
    if other ~= name and rec.deps and rec.deps[name] then out[#out + 1] = other end
  end
  table.sort(out)
  return out
end

function installer.remove(platform, state, name)
  local rec = state.packages[name]
  if not rec then return end
  delete_files(platform, rec)
  state.packages[name] = nil
  installer.save_state(platform, state)
end

-- dependencies nobody needs anymore and that weren't installed on purpose
function installer.orphans(state)
  local out = {}
  local changed = true
  local gone = {}
  while changed do
    changed = false
    for name, rec in pairs(state.packages) do
      if not gone[name] and not rec.explicit then
        local needed = false
        for other, orec in pairs(state.packages) do
          if not gone[other] and other ~= name and orec.deps and orec.deps[name] then needed = true break end
        end
        if not needed then
          gone[name] = true
          out[#out + 1] = name
          changed = true
        end
      end
    end
  end
  table.sort(out)
  return out
end

return installer

end

modules["ccpm.cli"] = function(...)
local registry = require("ccpm.registry")
local resolver = require("ccpm.resolver")
local installer = require("ccpm.installer")
local semver = require("ccpm.semver")

local cli = {}
cli.VERSION = "0.1.0"

local HELP = [[
ccpm - package manager for computercraft

  ccpm update                  download the package list
  ccpm search [word]           find packages
  ccpm info <package>          versions and dependencies
  ccpm install <pkg>[@range]   install, e.g. ccpm install args@^1.0
  ccpm upgrade                 update everything you installed
  ccpm remove <package>        remove a package
  ccpm list                    what's installed

  -y  don't ask   --force  remove even if needed]]

local function out(p, ...) p.out(table.concat({ ... })) end

local function confirm(p, opts, question)
  if opts.yes then return true end
  p.out(question .. " [y/N]", true)
  local answer = (p.read_line() or ""):lower()
  return answer == "y" or answer == "yes"
end

local function sorted_keys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  return keys
end

local function installed_versions(state)
  local fixed = {}
  for name, rec in pairs(state.packages) do fixed[name] = rec.version end
  return fixed
end

-- everything in the new solution that isn't installed in exactly that version
local function changes(state, chosen)
  local plan = {}
  for _, name in ipairs(sorted_keys(chosen)) do
    local rec = state.packages[name]
    if not rec or rec.version ~= chosen[name] then
      plan[#plan + 1] = { name = name, version = chosen[name], from = rec and rec.version }
    end
  end
  return plan
end

local function show_plan(p, plan, requested)
  for _, step in ipairs(plan) do
    local note = ""
    if step.from then note = "  (was " .. step.from .. ")"
    elseif not requested[step.name] then note = "  (needed by another package)" end
    out(p, "  ", step.name, " ", step.version, note)
  end
end

local commands = {}

function commands.update(p)
  local index, err = registry.fetch(p, p.registry_url)
  if not index then return false, err end
  local n = 0
  for _ in pairs(index.packages) do n = n + 1 end
  out(p, "package list updated, ", n, " packages")
  return true
end

function commands.search(p, args)
  local index, err = registry.load(p)
  if not index then return false, err end
  local found = registry.search(index, args[1])
  if #found == 0 then out(p, "nothing found") return true end
  for _, f in ipairs(found) do out(p, f.name, " ", f.latest, "  ", f.description) end
  return true
end

function commands.info(p, args)
  if not args[1] then return false, "info needs a package name" end
  local index, err = registry.load(p)
  if not index then return false, err end
  local pkg = index.packages[args[1]]
  if not pkg then return false, "there is no package called " .. args[1] end
  out(p, args[1], ": ", pkg.description or "")
  local versions = {}
  for v in pairs(pkg.versions) do versions[#versions + 1] = v end
  for _, v in ipairs(semver.sort_desc(versions)) do
    local deps = {}
    for _, d in ipairs(sorted_keys(pkg.versions[v].deps or {})) do deps[#deps + 1] = d .. " " .. pkg.versions[v].deps[d] end
    out(p, "  ", v, #deps > 0 and ("  needs " .. table.concat(deps, ", ")) or "")
  end
  return true
end

function commands.install(p, args, opts)
  if #args == 0 then return false, "install needs a package name" end
  local index, err = registry.load(p)
  if not index then return false, err end
  local state = installer.load_state(p)

  local requests, requested = {}, {}
  for _, a in ipairs(args) do
    local name, range = a:match("^([^@]+)@(.+)$")
    name = name or a
    range = range or "*"
    if not semver.range(range) then return false, "bad version range " .. range end
    requests[#requests + 1] = { name = name, range = range }
    requested[name] = range
  end

  -- installed packages stay where they are unless they're the ones being installed
  local fixed = installed_versions(state)
  for name in pairs(requested) do fixed[name] = nil end

  local chosen, rerr = resolver.resolve(index.packages, requests, fixed)
  if not chosen then return false, rerr end
  local plan = changes(state, chosen)
  if #plan == 0 then out(p, "already installed") return true end
  for _, step in ipairs(plan) do step.range = requested[step.name] end

  show_plan(p, plan, requested)
  if opts.dry_run or not confirm(p, opts, "install?") then return true end
  local explicit = {}
  for name in pairs(requested) do explicit[name] = true end
  installer.apply(p, index, state, plan, explicit)
  out(p, "done")
  return true
end

function commands.upgrade(p, args, opts)
  local index, err = registry.load(p)
  if not index then return false, err end
  local state = installer.load_state(p)
  local requests = {}
  for _, name in ipairs(sorted_keys(state.packages)) do
    local rec = state.packages[name]
    if rec.explicit then requests[#requests + 1] = { name = name, range = rec.range or "*" } end
  end
  if #requests == 0 then out(p, "nothing installed") return true end

  local chosen, rerr = resolver.resolve(index.packages, requests, {})
  if not chosen then return false, rerr end
  local plan = changes(state, chosen)
  if #plan == 0 then out(p, "everything is up to date") return true end
  show_plan(p, plan, {})
  if opts.dry_run or not confirm(p, opts, "upgrade?") then return true end
  installer.apply(p, index, state, plan, {})
  out(p, "done")
  return true
end

function commands.remove(p, args, opts)
  local name = args[1]
  if not name then return false, "remove needs a package name" end
  local state = installer.load_state(p)
  if not state.packages[name] then return false, name .. " isn't installed" end

  local needed_by = installer.dependents(state, name)
  if #needed_by > 0 and not opts.force then
    return false, name .. " is needed by " .. table.concat(needed_by, ", ") .. " (use --force to remove it anyway)"
  end
  if not confirm(p, opts, "remove " .. name .. "?") then return true end
  installer.remove(p, state, name)
  out(p, "removed ", name)

  -- clean up dependencies that are now unused
  for _, orphan in ipairs(installer.orphans(state)) do
    installer.remove(p, state, orphan)
    out(p, "removed ", orphan, " (nothing needs it anymore)")
  end
  return true
end

function commands.list(p)
  local state = installer.load_state(p)
  local names = sorted_keys(state.packages)
  if #names == 0 then out(p, "nothing installed, try: ccpm install args") return true end
  for _, name in ipairs(names) do
    local rec = state.packages[name]
    out(p, name, " ", rec.version, rec.explicit and "" or "  (dependency)")
  end
  return true
end

-- returns an exit code: 0 ok, 1 error, 2 wrong usage
function cli.main(p, argv)
  local args, opts = {}, {}
  for _, a in ipairs(argv) do
    if a == "-y" or a == "--yes" then opts.yes = true
    elseif a == "--force" then opts.force = true
    elseif a == "--dry-run" then opts.dry_run = true
    elseif a == "-h" or a == "--help" then args = { "help" } break
    elseif a == "-v" or a == "--version" then args = { "version" } break
    elseif a:sub(1, 1) == "-" then p.err("unknown option " .. a) return 2
    else args[#args + 1] = a end
  end

  local cmd = table.remove(args, 1)
  if not cmd or cmd == "help" then p.out(HELP) return cmd and 0 or 2 end
  if cmd == "version" then p.out("ccpm " .. cli.VERSION) return 0 end
  local aliases = { i = "install", rm = "remove", ls = "list", up = "upgrade" }
  local fn = commands[aliases[cmd] or cmd]
  if not fn then p.err("unknown command " .. cmd .. ", try ccpm help") return 2 end

  local ok, result, err = pcall(fn, p, args, opts)
  if not ok then p.err(tostring(result)) return 1 end
  if not result then p.err(err) return 1 end
  return 0
end

return cli

end

modules["ccpm.platform_cc"] = function(...)
-- the real computercraft side: files go through fs, downloads through http
local platform = {}

function platform.read(path)
  if not fs.exists(path) or fs.isDir(path) then return nil end
  local h = fs.open(path, "rb")
  if not h then return nil end
  local data = h.readAll()
  h.close()
  return data
end

function platform.write(path, data)
  local dir = fs.getDir(path)
  if dir ~= "" and not fs.exists(dir) then fs.makeDir(dir) end
  local h = assert(fs.open(path, "wb"), "can't write " .. path)
  h.write(data)
  h.close()
end

function platform.delete(path)
  if fs.exists(path) then fs.delete(path) end
  -- also drop the package folder once it's empty
  local dir = fs.getDir(path)
  if dir ~= "" and fs.isDir(dir) and #fs.list(dir) == 0 and dir:find("^lib/") then fs.delete(dir) end
end

function platform.get(url)
  if not http then return nil, "the http api is turned off on this server" end
  local h, err = http.get(url, nil, true)
  if not h then return nil, err end
  local code = h.getResponseCode()
  local body = h.readAll()
  h.close()
  if code ~= 200 then return nil, "HTTP " .. code end
  return body
end

function platform.out(text, no_newline)
  if no_newline then write(text .. " ") else print(text) end
end

function platform.err(text)
  if term.isColour() then term.setTextColour(colours.red) end
  print(text)
  if term.isColour() then term.setTextColour(colours.white) end
end

function platform.read_line()
  return read()
end

return platform

end

-- entry point inside computercraft: ccpm <command> ...
local platform = require("ccpm.platform_cc")
local cli = require("ccpm.cli")

local code = cli.main(platform, { ... })
if code ~= 0 then error("", 0) end
