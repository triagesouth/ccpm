-- lua build.lua
-- 1. packs src/ into one file, dist/ccpm.lua, so it's a single download in game
-- 2. writes registry/index.json from packages/*/package.json, with sizes and checksums
package.path = "src/?.lua;" .. package.path
local json = require("ccpm.json")
local checksum = require("ccpm.checksum")
local cli = require("ccpm.cli")

local RAW = "https://raw.githubusercontent.com/triagesouth/ccpm/main/"
local MODULES = { "json", "semver", "checksum", "resolver", "registry", "installer", "cli", "platform_cc" }
local PACKAGES = { "args", "log", "chestview" }

local function read(path)
  local f = assert(io.open(path, "rb"), "can't open " .. path)
  local data = f:read("*a")
  f:close()
  return data
end

local function write(path, data)
  local f = assert(io.open(path, "wb"), "can't write " .. path)
  f:write(data)
  f:close()
end

-- bundle
local parts = {
  "-- ccpm " .. cli.VERSION .. ", https://github.com/triagesouth/ccpm\n",
  "-- built from src/ by build.lua, edit those files instead\n",
  "local modules, loaded = {}, {}\n",
  "local function require(name)\n",
  "  if loaded[name] == nil then\n",
  "    local load = modules[name]\n",
  "    if not load then error(\"module not found: \" .. name, 2) end\n",
  "    loaded[name] = load(name)\n",
  "  end\n",
  "  return loaded[name]\n",
  "end\n",
}
for _, m in ipairs(MODULES) do
  parts[#parts + 1] = ("\nmodules[%q] = function(...)\n%s\nend\n"):format("ccpm." .. m, read("src/ccpm/" .. m .. ".lua"))
end
parts[#parts + 1] = "\n" .. read("src/main.lua")
local bundle = table.concat(parts)
assert(load(bundle, "=ccpm"), "bundle doesn't compile")
write("dist/ccpm.lua", bundle)
print(("dist/ccpm.lua  %d bytes"):format(#bundle))

-- registry
local index = { packages = {} }
for _, name in ipairs(PACKAGES) do
  local meta = json.decode(read("packages/" .. name .. "/package.json"))
  local pkg = { description = meta.description, versions = {} }
  for version, v in pairs(meta.versions) do
    local files = {}
    for _, path in ipairs(v.files) do
      local local_path = ("packages/%s/%s/%s"):format(name, version, path)
      local body = read(local_path)
      files[#files + 1] = { path = path, url = RAW .. local_path, size = #body, adler32 = checksum.adler32(body) }
    end
    -- empty deps are left out, an empty lua table would come out as [] in json
    pkg.versions[version] = { deps = (v.deps and next(v.deps)) and v.deps or nil, bin = v.bin, files = files }
  end
  index.packages[name] = pkg
end
write("registry/index.json", json.encode(index, true) .. "\n")
print("registry/index.json  " .. #PACKAGES .. " packages")
