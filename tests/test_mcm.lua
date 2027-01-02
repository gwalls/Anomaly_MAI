local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("mcm")

local mcm = setmetatable({}, { __index = _G })
local chunk = assert(loadfile(dir .. "/../gamedata/scripts/zz_nda_mcm.script"))
setfenv(chunk, mcm)()

local options = {}
local function collect(entries, path)
    for _, entry in ipairs(entries) do
        local here = path .. "/" .. entry.id
        if entry.gr then collect(entry.gr, here) end
        if entry.type == "check" or entry.type == "track" then options[here] = entry end
    end
end
mcm.ui_mcm = { get = function() end, get_opt_table = function(path) return options[path] end }
collect(mcm.on_mcm_load().gr, "nda")

local function press(button)
    local set = {}
    button({ CacheValue = function(_, path, key, value)
        local opt = options[path .. "/" .. key]
        t.ok(opt.type ~= "track" or value >= opt.min and value <= opt.max, key .. " fits its slider")
        set[key] = value
    end })
    return set
end

local calm = press(mcm.apply_preset_conservative)
local realistic = press(mcm.apply_preset_realistic)
local deadly = press(mcm.apply_preset_deadly)

t.eq(calm.walking_miss_multiplier, 0.6, "conservative walking odds")
t.eq(calm.standing_miss_multiplier, 0.3, "conservative standing odds")
t.eq(realistic.walking_miss_multiplier, 1.0, "realistic walking odds")
t.eq(realistic.standing_miss_multiplier, 0.5, "realistic standing odds")
t.eq(calm.base_detection_radius, 30, "conservative detection range")
t.eq(realistic.base_detection_radius, 20, "realistic detection range")
t.eq(calm.squad_share_radius, 30, "conservative sharing range")
t.eq(realistic.squad_share_radius, 15, "realistic sharing range")
t.eq(calm.shared_squad_memory, true, "conservative squads share")
t.eq(realistic.shared_squad_memory, true, "realistic squads share")
t.eq(deadly.shared_squad_memory, false, "deadly squads don't share")
t.eq(deadly.squad_share_radius, 15, "deadly sharing range if turned back on")
t.eq(deadly.base_detection_radius, 15, "deadly detection range")
t.eq(deadly.running_miss_multiplier, 1.4, "deadly running odds")
t.eq(deadly.combat_miss_multiplier, 1.6, "deadly combat odds")

local PROTECTED = {
    bubble_enabled = true, combat_only_damage = true, walking_immunity = true, standing_immunity = true,
    kill_rate_limit = true, kill_cap_global = 3, active_during_surge = false,
}
for key, value in pairs(PROTECTED) do t.eq(calm[key], value, "conservative " .. key) end
for i, chance in ipairs({ 70, 60, 50, 40, 30, 20, 10, 5 }) do
    local rank = ({ "novice", "trainee", "experienced", "professional", "veteran", "expert", "master", "legend" })[i]
    t.eq(calm["rank_" .. rank .. "_miss_chance"], chance, "conservative odds for " .. rank)
end

for path, opt in pairs(options) do
    local key = path:match("[^/]+$")
    if realistic[key] ~= nil then t.eq(opt.def, realistic[key], "realistic is the default for " .. key) end
end
local menu = mcm.ui_mcm
mcm.ui_mcm = false
t.eq(mcm.get_config("combat_only_damage"), false, "defaults apply without MCM")
t.eq(mcm.get_config("base_detection_radius"), 20, "default range without MCM")
mcm.ui_mcm = menu

local RANKS = { "novice", "trainee", "experienced", "professional", "veteran", "expert", "master", "legend" }
local REALISTIC = { 75, 65, 55, 45, 35, 20, 10, 5 }
local DEADLY = { 85, 75, 60, 50, 40, 25, 10, 5 }
for i, rank in ipairs(RANKS) do
    local key = "rank_" .. rank .. "_miss_chance"
    t.eq(realistic[key], REALISTIC[i], "realistic odds for " .. rank)
    t.eq(deadly[key], DEADLY[i], "deadly odds for " .. rank)
end

local expected = {
    bubble_enabled = true, combat_only_damage = true, walking_immunity = true, standing_immunity = true,
    kill_rate_limit = true, active_during_surge = true, standing_miss_multiplier = true, walking_miss_multiplier = true,
    squad_share_radius = true, base_detection_radius = true,
    rank_novice_miss_chance = true, rank_trainee_miss_chance = true, rank_experienced_miss_chance = true,
    rank_professional_miss_chance = true, rank_veteran_miss_chance = true,
}
for key, value in pairs(calm) do
    t.eq(realistic[key] ~= value, expected[key] == true, "realistic differs from conservative on " .. key)
end

local harsher = {
    shared_squad_memory = true, base_detection_radius = true,
    running_miss_multiplier = true, combat_miss_multiplier = true,
    rank_novice_miss_chance = true, rank_trainee_miss_chance = true, rank_experienced_miss_chance = true,
    rank_professional_miss_chance = true, rank_veteran_miss_chance = true, rank_expert_miss_chance = true,
}
for key, value in pairs(realistic) do
    t.eq(deadly[key] ~= value, harsher[key] == true, "deadly differs from realistic on " .. key)
end
for key, opt in pairs(options) do
    if opt.type == "track" then
        local id = key:match("[^/]+$")
        for name, set in pairs({ conservative = calm, realistic = realistic, deadly = deadly }) do
            if set[id] then
                local steps = (set[id] - opt.min) / opt.step
                t.ok(math.abs(steps - math.floor(steps + 0.5)) < 1e-6, name .. " " .. id .. " lands on a slider step")
            end
        end
    end
end
t.ok(calm.mod_enabled == nil and calm.debug_mode == nil, "presets leave General and Debug alone")
