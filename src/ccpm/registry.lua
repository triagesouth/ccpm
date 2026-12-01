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
