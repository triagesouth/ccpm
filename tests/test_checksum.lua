local t = require("t")
local checksum = require("ccpm.checksum")

local tests = {}

function tests.known_values()
  -- reference values from zlib's adler32
  t.eq(checksum.adler32(""), "00000001")
  t.eq(checksum.adler32("Wikipedia"), "11e60398")
  t.eq(checksum.adler32("abc"), "024d0127")
end

function tests.long_input_does_not_overflow()
  local s = string.rep("\255", 100000)
  t.eq(checksum.adler32(s), "149a302c") -- from python zlib.adler32
end

function tests.one_byte_changes_it()
  t.ok(checksum.adler32("hello world") ~= checksum.adler32("hello World"))
end

return tests
