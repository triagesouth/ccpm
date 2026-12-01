-- log 1.0.0: logging to the screen and a file in /logs
--   local log = require("log").new("farm", { level = "info" })
--   log:info("harvested %d wheat", 64)
local log = {}

local LEVELS = { debug = 1, info = 2, warn = 3, error = 4 }
local COLOURS = { debug = "lightGrey", info = "white", warn = "yellow", error = "red" }

local Logger = {}
Logger.__index = Logger

function log.new(name, opts)
  opts = opts or {}
  local level = opts.level or "info"
  if not LEVELS[level] then error("unknown log level " .. tostring(level), 2) end
  return setmetatable({
    name = name,
    level = LEVELS[level],
    file = opts.file == nil and ("/logs/" .. name .. ".log") or opts.file,
    screen = opts.screen ~= false,
    max_size = opts.max_size or 64 * 1024,
  }, Logger)
end

local function timestamp()
  if os.date then return os.date("%Y-%m-%d %H:%M:%S") end
  return ("day %d %s"):format(os.day(), textutils.formatTime(os.time(), true))
end

-- keeps one old file around: farm.log -> farm.log.1
local function rotate(path, max)
  if fs.exists(path) and fs.getSize(path) > max then
    if fs.exists(path .. ".1") then fs.delete(path .. ".1") end
    fs.move(path, path .. ".1")
  end
end

function Logger:write(level, msg, ...)
  if LEVELS[level] < self.level then return end
  if select("#", ...) > 0 then msg = msg:format(...) end
  local line = ("%s [%s] %s"):format(timestamp(), level:upper(), msg)

  if self.screen and term then
    local colour = colours and colours[COLOURS[level]]
    if colour and term.isColour() then term.setTextColour(colour) end
    print(line)
    if colour and term.isColour() then term.setTextColour(colours.white) end
  end
  if self.file then
    rotate(self.file, self.max_size)
    local h = fs.open(self.file, "a")
    if h then
      h.writeLine(line)
      h.close()
    end
  end
end

function Logger:debug(...) self:write("debug", ...) end
function Logger:info(...) self:write("info", ...) end
function Logger:warn(...) self:write("warn", ...) end
function Logger:error(...) self:write("error", ...) end

return log
