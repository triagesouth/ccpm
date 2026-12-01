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
