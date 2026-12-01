local t = require("t")
local json = require("ccpm.json")

local tests = {}

function tests.decodes_nested_values()
  local v = json.decode('{"a": [1, 2.5, -3e2, true, false, null], "b": {"c": "x\\ny \\"z\\" \\u00e9"}}')
  t.eq(v.a[1], 1)
  t.eq(v.a[2], 2.5)
  t.eq(v.a[3], -300)
  t.eq(v.a[4], true)
  t.eq(v.a[5], false)
  t.eq(v.a[6], json.null)
  t.eq(v.b.c, 'x\ny "z" \195\169')
end

function tests.empty_things()
  t.same(json.decode("{}"), {})
  t.same(json.decode("[ ]"), {})
  t.eq(json.decode('""'), "")
end

function tests.round_trip_is_stable()
  local data = { b = { 1, 2, { c = "d" } }, a = "x", n = 42 }
  local text = json.encode(data)
  t.eq(text, '{"a":"x","b":[1,2,{"c":"d"}],"n":42}')
  t.same(json.decode(text), data)
  t.same(json.decode(json.encode(data, true)), data)
end

function tests.escapes_control_characters()
  t.eq(json.encode("a\tb\1"), '"a\\tb\\u0001"')
end

function tests.errors_say_where()
  t.fails(function() json.decode('{"a": 1,\n "b" 2}') end, "line 2")
  t.fails(function() json.decode("[1, 2") end, "unexpected end")
  t.fails(function() json.decode('{"a": 1} x') end, "trailing data")
  t.fails(function() json.decode('"unterminated') end, "unterminated string")
end

function tests.refuses_mixed_tables()
  t.fails(function() json.encode({ 1, 2, x = 3 }) end, "keys have to be strings")
end

return tests
