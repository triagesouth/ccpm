-- lua tests/run.lua   (from the repo root, works with lua 5.2 to 5.4)
package.path = "src/?.lua;tests/?.lua;" .. package.path

local files = { "test_json", "test_semver", "test_checksum", "test_resolver", "test_cli", "test_bundle", "test_packages" }
local passed, failed = 0, 0

for _, file in ipairs(files) do
  local tests = require(file)
  local names = {}
  for name in pairs(tests) do names[#names + 1] = name end
  table.sort(names)
  for _, name in ipairs(names) do
    local ok, err = pcall(tests[name])
    if ok then
      passed = passed + 1
    else
      failed = failed + 1
      print(("FAIL %s: %s\n     %s"):format(file, name, tostring(err)))
    end
  end
end

print(("%s  %d passed, %d failed"):format(_VERSION, passed, failed))
os.exit(failed == 0 and 0 or 1)
