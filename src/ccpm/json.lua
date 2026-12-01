-- small json encoder/decoder, works on lua 5.2+ and inside computercraft
local json = {}

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function is_array(t)
  local n = 0
  for k in pairs(t) do
    if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
    n = n + 1
  end
  for i = 1, n do if t[i] == nil then return false end end
  return true, n
end

local function encode(v, indent, depth)
  local t = type(v)
  if v == nil or v == json.null then return "null" end
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then error("can't encode " .. tostring(v)) end
    if v % 1 == 0 and v > -1e15 and v < 1e15 then return string.format("%d", v) end
    return string.format("%.14g", v)
  end
  if t == "string" then
    return '"' .. v:gsub('[%c"\\]', function(c)
      return escapes[c] or string.format("\\u%04x", c:byte())
    end) .. '"'
  end
  if t ~= "table" then error("can't encode a " .. t) end

  local nl, pad, pad_in = "", "", ""
  if indent then
    nl = "\n"
    pad = string.rep(indent, depth)
    pad_in = string.rep(indent, depth + 1)
  end
  local sep = indent and ": " or ":"

  local arr, n = is_array(v)
  if arr then
    if n == 0 then return "[]" end
    local parts = {}
    for i = 1, n do parts[i] = pad_in .. encode(v[i], indent, depth + 1) end
    return "[" .. nl .. table.concat(parts, "," .. nl) .. nl .. pad .. "]"
  end

  -- sorted keys so the output is the same every time
  local keys = {}
  for k in pairs(v) do
    if type(k) ~= "string" then error("object keys have to be strings") end
    keys[#keys + 1] = k
  end
  if #keys == 0 then return "{}" end
  table.sort(keys)
  local parts = {}
  for i, k in ipairs(keys) do
    parts[i] = pad_in .. encode(k) .. sep .. encode(v[k], indent, depth + 1)
  end
  return "{" .. nl .. table.concat(parts, "," .. nl) .. nl .. pad .. "}"
end

function json.encode(v, pretty)
  return encode(v, pretty and "  " or nil, 0)
end

-- decoding

json.null = setmetatable({}, { __tostring = function() return "null" end })

local function fail(str, pos, msg)
  local line = 1
  for _ in str:sub(1, pos):gmatch("\n") do line = line + 1 end
  error(("json: %s at line %d"):format(msg, line), 0)
end

local function skip(str, pos)
  return str:find("[^ \t\r\n]", pos) or #str + 1
end

local decode_value

local function decode_string(str, pos)
  local out, i = {}, pos + 1
  while true do
    local c = str:sub(i, i)
    if c == "" then fail(str, pos, "unterminated string") end
    if c == '"' then return table.concat(out), i + 1 end
    if c == "\\" then
      local e = str:sub(i + 1, i + 1)
      local simple = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
      if simple[e] then
        out[#out + 1] = simple[e]
        i = i + 2
      elseif e == "u" then
        local hex = str:sub(i + 2, i + 5)
        local code = tonumber(hex, 16)
        if not code or #hex < 4 then fail(str, i, "bad \\u escape") end
        -- utf-8 encode, surrogate pairs are rare enough in package files to skip
        if code < 0x80 then
          out[#out + 1] = string.char(code)
        elseif code < 0x800 then
          out[#out + 1] = string.char(0xC0 + math.floor(code / 64), 0x80 + code % 64)
        else
          out[#out + 1] = string.char(0xE0 + math.floor(code / 4096), 0x80 + math.floor(code / 64) % 64, 0x80 + code % 64)
        end
        i = i + 6
      else
        fail(str, i, "bad escape \\" .. e)
      end
    else
      out[#out + 1] = c
      i = i + 1
    end
  end
end

local function decode_number(str, pos)
  local num = str:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
  local n = num and tonumber(num)
  if not n then fail(str, pos, "bad number") end
  return n, pos + #num
end

local literals = { ["true"] = true, ["false"] = false, ["null"] = json.null }

function decode_value(str, pos)
  pos = skip(str, pos)
  local c = str:sub(pos, pos)
  if c == "{" then
    local obj = {}
    pos = skip(str, pos + 1)
    if str:sub(pos, pos) == "}" then return obj, pos + 1 end
    while true do
      if str:sub(pos, pos) ~= '"' then fail(str, pos, "expected a key") end
      local key
      key, pos = decode_string(str, pos)
      pos = skip(str, pos)
      if str:sub(pos, pos) ~= ":" then fail(str, pos, "expected ':'") end
      obj[key], pos = decode_value(str, pos + 1)
      pos = skip(str, pos)
      local d = str:sub(pos, pos)
      if d == "}" then return obj, pos + 1 end
      if d == "" then fail(str, pos, "unexpected end") end
      if d ~= "," then fail(str, pos, "expected ',' or '}'") end
      pos = skip(str, pos + 1)
    end
  elseif c == "[" then
    local arr = {}
    pos = skip(str, pos + 1)
    if str:sub(pos, pos) == "]" then return arr, pos + 1 end
    while true do
      arr[#arr + 1], pos = decode_value(str, pos)
      pos = skip(str, pos)
      local d = str:sub(pos, pos)
      if d == "]" then return arr, pos + 1 end
      if d == "" then fail(str, pos, "unexpected end") end
      if d ~= "," then fail(str, pos, "expected ',' or ']'") end
      pos = pos + 1
    end
  elseif c == '"' then
    return decode_string(str, pos)
  elseif c == "-" or c:match("%d") then
    return decode_number(str, pos)
  else
    for word, value in pairs(literals) do
      if str:sub(pos, pos + #word - 1) == word then return value, pos + #word end
    end
    fail(str, pos, c == "" and "unexpected end" or "unexpected '" .. c .. "'")
  end
end

function json.decode(str)
  if type(str) ~= "string" then error("json.decode needs a string", 2) end
  local value, pos = decode_value(str, 1)
  pos = skip(str, pos)
  if pos <= #str then fail(str, pos, "trailing data") end
  return value
end

return json
