-- adler-32, only needs + and %, so it runs on every lua without bit operations.
-- it's for catching broken downloads, not for security
local checksum = {}

function checksum.adler32(s)
  local a, b = 1, 0
  local MOD = 65521
  -- add up in blocks so the sums stay small, then take the modulo once per block
  local i, n = 1, #s
  while i <= n do
    local last = math.min(i + 3799, n)
    for j = i, last do
      a = a + s:byte(j)
      b = b + a
    end
    a = a % MOD
    b = b % MOD
    i = last + 1
  end
  return string.format("%08x", b * 65536 + a)
end

return checksum
