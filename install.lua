-- run this in computercraft to install ccpm:
--   wget run https://raw.githubusercontent.com/triagesouth/ccpm/main/install.lua
local URL = "https://raw.githubusercontent.com/triagesouth/ccpm/main/dist/ccpm.lua"

if not http then error("the http api is turned off on this server, ask an admin to enable it", 0) end

print("downloading ccpm...")
local h, err = http.get(URL, nil, true)
if not h then error("download failed: " .. tostring(err), 0) end
local code = h.readAll()
h.close()

if not fs.exists("/bin") then fs.makeDir("/bin") end
local f = fs.open("/bin/ccpm.lua", "wb")
f.write(code)
f.close()

-- make /bin a program folder on every boot
local line = 'shell.setPath(shell.path() .. ":/bin")'
local startup = ""
if fs.exists("/startup.lua") then
  local r = fs.open("/startup.lua", "r")
  startup = r.readAll()
  r.close()
end
if not startup:find(line, 1, true) then
  local s = fs.open("/startup.lua", "a")
  s.write(line .. "\n")
  s.close()
end
shell.setPath(shell.path() .. ":/bin")

print("installed, try: ccpm update")
