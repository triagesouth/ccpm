-- tiny assert helpers for the tests
local t = {}

local function show(v)
  if type(v) == "string" then return string.format("%q", v) end
  return tostring(v)
end

function t.eq(actual, expected, msg)
  if actual ~= expected then
    error((msg and msg .. ": " or "") .. "expected " .. show(expected) .. ", got " .. show(actual), 2)
  end
end

function t.ok(v, msg)
  if not v then error(msg or "expected something truthy", 2) end
end

function t.same(a, b, path)
  path = path or "value"
  if type(a) ~= "table" or type(b) ~= "table" then
    if a ~= b then error(path .. ": expected " .. show(b) .. ", got " .. show(a), 2) end
    return
  end
  for k, v in pairs(b) do t.same(a[k], v, path .. "." .. tostring(k)) end
  for k in pairs(a) do
    if b[k] == nil then error(path .. "." .. tostring(k) .. " shouldn't be there", 2) end
  end
end

function t.fails(fn, pattern)
  local ok, err = pcall(fn)
  if ok then error("expected an error", 2) end
  if pattern and not tostring(err):find(pattern, 1, true) then
    error("error was " .. show(tostring(err)) .. ", expected it to contain " .. show(pattern), 2)
  end
end

function t.contains(s, part)
  if not tostring(s):find(part, 1, true) then error(show(s) .. " doesn't contain " .. show(part), 2) end
end

return t
