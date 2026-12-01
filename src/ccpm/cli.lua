local registry = require("ccpm.registry")
local resolver = require("ccpm.resolver")
local installer = require("ccpm.installer")
local semver = require("ccpm.semver")

local cli = {}
cli.VERSION = "0.1.0"

local HELP = [[
ccpm - package manager for computercraft

  ccpm update                  download the package list
  ccpm search [word]           find packages
  ccpm info <package>          versions and dependencies
  ccpm install <pkg>[@range]   install, e.g. ccpm install args@^1.0
  ccpm upgrade                 update everything you installed
  ccpm remove <package>        remove a package
  ccpm list                    what's installed

  -y  don't ask   --force  remove even if needed]]

local function out(p, ...) p.out(table.concat({ ... })) end

local function confirm(p, opts, question)
  if opts.yes then return true end
  p.out(question .. " [y/N]", true)
  local answer = (p.read_line() or ""):lower()
  return answer == "y" or answer == "yes"
end

local function sorted_keys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys)
  return keys
end

local function installed_versions(state)
  local fixed = {}
  for name, rec in pairs(state.packages) do fixed[name] = rec.version end
  return fixed
end

-- everything in the new solution that isn't installed in exactly that version
local function changes(state, chosen)
  local plan = {}
  for _, name in ipairs(sorted_keys(chosen)) do
    local rec = state.packages[name]
    if not rec or rec.version ~= chosen[name] then
      plan[#plan + 1] = { name = name, version = chosen[name], from = rec and rec.version }
    end
  end
  return plan
end

local function show_plan(p, plan, requested)
  for _, step in ipairs(plan) do
    local note = ""
    if step.from then note = "  (was " .. step.from .. ")"
    elseif not requested[step.name] then note = "  (needed by another package)" end
    out(p, "  ", step.name, " ", step.version, note)
  end
end

local commands = {}

function commands.update(p)
  local index, err = registry.fetch(p, p.registry_url)
  if not index then return false, err end
  local n = 0
  for _ in pairs(index.packages) do n = n + 1 end
  out(p, "package list updated, ", n, " packages")
  return true
end

function commands.search(p, args)
  local index, err = registry.load(p)
  if not index then return false, err end
  local found = registry.search(index, args[1])
  if #found == 0 then out(p, "nothing found") return true end
  for _, f in ipairs(found) do out(p, f.name, " ", f.latest, "  ", f.description) end
  return true
end

function commands.info(p, args)
  if not args[1] then return false, "info needs a package name" end
  local index, err = registry.load(p)
  if not index then return false, err end
  local pkg = index.packages[args[1]]
  if not pkg then return false, "there is no package called " .. args[1] end
  out(p, args[1], ": ", pkg.description or "")
  local versions = {}
  for v in pairs(pkg.versions) do versions[#versions + 1] = v end
  for _, v in ipairs(semver.sort_desc(versions)) do
    local deps = {}
    for _, d in ipairs(sorted_keys(pkg.versions[v].deps or {})) do deps[#deps + 1] = d .. " " .. pkg.versions[v].deps[d] end
    out(p, "  ", v, #deps > 0 and ("  needs " .. table.concat(deps, ", ")) or "")
  end
  return true
end

function commands.install(p, args, opts)
  if #args == 0 then return false, "install needs a package name" end
  local index, err = registry.load(p)
  if not index then return false, err end
  local state = installer.load_state(p)

  local requests, requested = {}, {}
  for _, a in ipairs(args) do
    local name, range = a:match("^([^@]+)@(.+)$")
    name = name or a
    range = range or "*"
    if not semver.range(range) then return false, "bad version range " .. range end
    requests[#requests + 1] = { name = name, range = range }
    requested[name] = range
  end

  -- installed packages stay where they are unless they're the ones being installed
  local fixed = installed_versions(state)
  for name in pairs(requested) do fixed[name] = nil end

  local chosen, rerr = resolver.resolve(index.packages, requests, fixed)
  if not chosen then return false, rerr end
  local plan = changes(state, chosen)
  if #plan == 0 then out(p, "already installed") return true end
  for _, step in ipairs(plan) do step.range = requested[step.name] end

  show_plan(p, plan, requested)
  if opts.dry_run or not confirm(p, opts, "install?") then return true end
  local explicit = {}
  for name in pairs(requested) do explicit[name] = true end
  installer.apply(p, index, state, plan, explicit)
  out(p, "done")
  return true
end

function commands.upgrade(p, args, opts)
  local index, err = registry.load(p)
  if not index then return false, err end
  local state = installer.load_state(p)
  local requests = {}
  for _, name in ipairs(sorted_keys(state.packages)) do
    local rec = state.packages[name]
    if rec.explicit then requests[#requests + 1] = { name = name, range = rec.range or "*" } end
  end
  if #requests == 0 then out(p, "nothing installed") return true end

  local chosen, rerr = resolver.resolve(index.packages, requests, {})
  if not chosen then return false, rerr end
  local plan = changes(state, chosen)
  if #plan == 0 then out(p, "everything is up to date") return true end
  show_plan(p, plan, {})
  if opts.dry_run or not confirm(p, opts, "upgrade?") then return true end
  installer.apply(p, index, state, plan, {})
  out(p, "done")
  return true
end

function commands.remove(p, args, opts)
  local name = args[1]
  if not name then return false, "remove needs a package name" end
  local state = installer.load_state(p)
  if not state.packages[name] then return false, name .. " isn't installed" end

  local needed_by = installer.dependents(state, name)
  if #needed_by > 0 and not opts.force then
    return false, name .. " is needed by " .. table.concat(needed_by, ", ") .. " (use --force to remove it anyway)"
  end
  if not confirm(p, opts, "remove " .. name .. "?") then return true end
  installer.remove(p, state, name)
  out(p, "removed ", name)

  -- clean up dependencies that are now unused
  for _, orphan in ipairs(installer.orphans(state)) do
    installer.remove(p, state, orphan)
    out(p, "removed ", orphan, " (nothing needs it anymore)")
  end
  return true
end

function commands.list(p)
  local state = installer.load_state(p)
  local names = sorted_keys(state.packages)
  if #names == 0 then out(p, "nothing installed, try: ccpm install args") return true end
  for _, name in ipairs(names) do
    local rec = state.packages[name]
    out(p, name, " ", rec.version, rec.explicit and "" or "  (dependency)")
  end
  return true
end

-- returns an exit code: 0 ok, 1 error, 2 wrong usage
function cli.main(p, argv)
  local args, opts = {}, {}
  for _, a in ipairs(argv) do
    if a == "-y" or a == "--yes" then opts.yes = true
    elseif a == "--force" then opts.force = true
    elseif a == "--dry-run" then opts.dry_run = true
    elseif a == "-h" or a == "--help" then args = { "help" } break
    elseif a == "-v" or a == "--version" then args = { "version" } break
    elseif a:sub(1, 1) == "-" then p.err("unknown option " .. a) return 2
    else args[#args + 1] = a end
  end

  local cmd = table.remove(args, 1)
  if not cmd or cmd == "help" then p.out(HELP) return cmd and 0 or 2 end
  if cmd == "version" then p.out("ccpm " .. cli.VERSION) return 0 end
  local aliases = { i = "install", rm = "remove", ls = "list", up = "upgrade" }
  local fn = commands[aliases[cmd] or cmd]
  if not fn then p.err("unknown command " .. cmd .. ", try ccpm help") return 2 end

  local ok, result, err = pcall(fn, p, args, opts)
  if not ok then p.err(tostring(result)) return 1 end
  if not result then p.err(err) return 1 end
  return 0
end

return cli
