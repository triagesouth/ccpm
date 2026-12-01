-- chestview: lists what's in a chest (or any inventory) next to the computer
--   chestview                    first inventory it finds
--   chestview -s left            the one on the left
--   chestview --search iron      only items with "iron" in the name
package.path = "/lib/?.lua;/lib/?/init.lua;" .. package.path
local args = require("args")

local spec = { options = { side = "s", search = "f" }, flags = { help = "h" } }
local ok, opts = pcall(args.parse, { ... }, spec)
if not ok or opts.help then
  if not ok then printError(opts) end
  print("usage: chestview [-s side] [--search word]")
  return
end

local inv
if opts.side then
  inv = peripheral.wrap(opts.side)
  if not inv or not inv.list then error("there's no inventory on side " .. opts.side, 0) end
else
  inv = peripheral.find("inventory")
  if not inv then error("no chest found, put one next to the computer or use -s <side>", 0) end
end

-- add up stacks of the same item
local totals, names = {}, {}
local used = 0
for slot, item in pairs(inv.list()) do
  used = used + 1
  totals[item.name] = (totals[item.name] or 0) + item.count
  -- any slot with this item can give us the display name, the order of pairs isn't fixed
  if not names[item.name] and inv.getItemDetail then
    local detail = inv.getItemDetail(slot)
    names[item.name] = detail and detail.displayName
  end
end
for id in pairs(totals) do
  if not names[id] then names[id] = id:gsub("^.-:", "") end
end

local rows = {}
local search = opts.search and opts.search:lower()
for id, count in pairs(totals) do
  if not search or names[id]:lower():find(search, 1, true) or id:find(search, 1, true) then
    rows[#rows + 1] = { names[id], count }
  end
end
table.sort(rows, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)

if #rows == 0 then
  print(search and "nothing matching " .. opts.search or "the chest is empty")
  return
end

local lines, total = {}, 0
for _, r in ipairs(rows) do
  lines[#lines + 1] = { r[1], tostring(r[2]) }
  total = total + r[2]
end
textutils.pagedTabulate(colours.yellow, { "item", "count" }, colours.white, table.unpack(lines))
print(("%d items, %d kinds, %d of %d slots used"):format(total, #rows, used, inv.size()))
