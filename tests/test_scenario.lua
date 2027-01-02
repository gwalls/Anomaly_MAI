local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local run = require("scenario")
local t = H.suite("scenario")

local w = run(H, {})

t.eq(w:count("PCALL_FAIL"), 0, "no guarded engine call failed")
t.eq(w:count("TICK_FAIL"), 0, "no tick failed")

local expected = {
    { "restrictor type 2%->0 on zone_mine_gravitational_weak_01", "a type 2 wall is retyped" },
    { "restrictor type 3%->0 on zone_mine_electric_weak_02", "a type 3 zone is registered" },
    { "%[DETECT%] %[.-%] %(.-%) detected %[", "detection rolls run" },
    { "%[fighter%] first contact %-> discovered %[zone_mine_electric_weak_02%]", "a touch is a discovery" },
    { "%[fighter%] sprinting through %(in contact, single%)", "repeated hits lead to a sprint" },
    { "%[fighter%] cleared %(out of damage AoE%)", "the sprint ends clear of the zone" },
    { "%[parked%] sprinting through %(parked in zone, single%)", "a parked NPC sprints out" },
    { "%[stuck%] stalled: ", "an NPC with no progress stalls" },
    { "%[stuck%] wounded %-> sprint cancelled", "a sprint is cancelled when the NPC goes down" },
    { "%[roamer%] recalled %[zone_mine_gravitational_weak_01%]", "a known zone is recalled outside detection range" },
    { "%[blind%] engine inside_anomaly%(%) caught %[zone_mine_acidic_weak_08%]", "engine contact covers a zone with no shape test" },
    { "%[walker%] .* walked into %[esc_zone_burning_fuzz_0000%] .*ignored type", "an ignored zone is tagged" },
    { "%[NDA%]%[DEATH%] victim %(professional Duty%) killed by zone_mine_gravitational_strong_03", "an anomaly death is reported" },
    { "API touch zone_mine_gravitational_strong_03 story %-> false", "a story NPC is protected" },
    { "API touch zone_mine_electric_weak_02 monolith %-> false", "monolith is protected by default" },
    { "API hit fighter %-> 0.460", "armor reduces anomaly damage" },
    { "NDA disabled %- reset anomaly flags", "switching the mod off resets stalkers" },
    { "Showing %d+ anomaly markers", "debug markers can be shown" },
}
for _, e in ipairs(expected) do
    t.ok(w:count(e[1]) > 0, e[2])
end

t.eq(w:count("%[CONTACT%] %[downed%].*sprinting"), 0, "sanity: contact lines are not sprint lines")
local downed_sprints_while_wounded = 0
local wounded_until = 100000 + 14 * 2000
for _, line in ipairs(w:lines("%[downed%] sprinting through %(in contact")) do
    local stamp = tonumber(line:match("^%[(%d+)%]"))
    if stamp and stamp <= wounded_until then downed_sprints_while_wounded = downed_sprints_while_wounded + 1 end
end
t.eq(downed_sprints_while_wounded, 0, "a wounded NPC is not sprinted while it is down")
t.eq(w.far:in_restrictions(), "", "an NPC far from every zone is untouched")

t.done()
