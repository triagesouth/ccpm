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
