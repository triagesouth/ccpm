-- loads the built dist/ccpm.lua like computercraft would, with fake fs/http/term globals,
-- so the actual file people download gets tested, not just the modules
local t = require("t")
local json = require("ccpm.json")

local tests = {}

local function fake_computer(urls)
  local files, printed = {}, {}
  local function handle_for_read(data)
    return { readAll = function() return data end, close = function() end }
  end
  local env = {
    print = function(...)
      local parts = {}
      for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
      printed[#printed + 1] = table.concat(parts, " ")
    end,
    write = function(s) printed[#printed + 1] = s end,
    read = function() return "y" end,
    term = { isColour = function() return false end, setTextColour = function() end },
    colours = { red = 1, white = 2 },
    fs = {
      exists = function(p)
        if files[p] then return true end
        for k in pairs(files) do if k:sub(1, #p + 1) == p .. "/" then return true end end
        return false
      end,
      isDir = function(p) return files[p] == nil end,
      getDir = function(p) return (p:gsub("^/", ""):match("^(.*)/[^/]*$")) or "" end,
      makeDir = function() end,
      list = function() return {} end,
      delete = function(p) files[p] = nil end,
      open = function(p, mode)
        if mode:sub(1, 1) == "r" then
          return files[p] and handle_for_read(files[p]) or nil
        end
        local buf = {}
        return {
          write = function(s) buf[#buf + 1] = s end,
          close = function() files[p] = table.concat(buf) end,
        }
      end,
    },
    http = {
      get = function(url)
        local body = urls[url]
        if not body then return nil, "Not found" end
        return { getResponseCode = function() return 200 end, readAll = function() return body end, close = function() end }
      end,
    },
  }
  setmetatable(env, { __index = _G })
  return env, files, printed
end

local function run(env, ...)
  local f = io.open("dist/ccpm.lua", "rb")
  local code = f:read("*a")
  f:close()
  local chunk = assert(load(code, "=ccpm", "t", env))
  return pcall(chunk, ...)
end

function tests.built_file_installs_a_package()
  local f = io.open("registry/index.json", "rb")
  local index_text = f:read("*a")
  f:close()
  local index = json.decode(index_text)

  -- serve the real registry and the real package files from disk
  local urls = { ["https://raw.githubusercontent.com/triagesouth/ccpm/main/registry/index.json"] = index_text }
  for _, pkg in pairs(index.packages) do
    for _, v in pairs(pkg.versions) do
      for _, file in ipairs(v.files) do
        local path = file.url:match("/main/(.+)$")
        local h = io.open(path, "rb")
        urls[file.url] = h:read("*a")
        h:close()
      end
    end
  end

  local env, files, printed = fake_computer(urls)
  t.ok(run(env, "update"), "update failed")
  t.ok(run(env, "install", "chestview", "-y"), "install failed: " .. table.concat(printed, " | "))
  t.ok(files["/lib/args/init.lua"]:find("args 1.1.0", 1, true), "newest args installed")
  t.ok(files["/bin/chestview.lua"], "bin stub written")

  local ok = run(env, "remove", "nothing-like-this", "-y")
  t.eq(ok, false, "errors end the program with an error, so shell.run reports failure")
end

return tests
