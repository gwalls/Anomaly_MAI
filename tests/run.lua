local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
H.standalone = false

local suites = {
    "core", "state", "cache", "markers", "npc", "kill_limit", "flee", "damage", "restrictions", "push",
    "avoidance", "deaths", "main", "script_guard", "scenario", "spawn_guard", "stats", "mcm",
}

for _, name in ipairs(suites) do
    local ok, err = pcall(dofile, dir .. "/test_" .. name .. ".lua")
    if not ok then
        H.failed = H.failed + 1
        print("ERROR " .. name .. ": " .. tostring(err))
    end
end

print(string.format("total          %d passed, %d failed", H.passed, H.failed))
os.exit(H.failed == 0 and 0 or 1)
