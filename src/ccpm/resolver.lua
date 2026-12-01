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
