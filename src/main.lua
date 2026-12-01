-- entry point inside computercraft: ccpm <command> ...
local platform = require("ccpm.platform_cc")
local cli = require("ccpm.cli")

local code = cli.main(platform, { ... })
if code ~= 0 then error("", 0) end
