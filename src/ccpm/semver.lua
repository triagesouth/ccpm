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
