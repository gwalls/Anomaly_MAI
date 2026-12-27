local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("stats")
local stats = dofile(dir .. "/../playtests/stats.lua")

local function log(text)
    return (text:gsub("^\n", "")):gmatch("[^\n]+")
end

local BASE = [[
* [10:00:00.000]  loading script _G.script
[10:00:05.000] [10000][NDA][CACHE] Rebuilt: 80 anomalies on l06_rostok (skipped 1: zone_disabled=0 always=1 nopos=0 noname=0)
[10:00:06.000] [11000][NDA][DETECT] [sim_a] (novice) detected [zone_mine_thermal_weak1] (roll 63 > 15%)
[10:00:06.000] [11000][NDA][DETECT] [sim_b] (novice) detected [zone_mine_thermal_weak1] (roll 63 > 15%)
[10:00:06.000] [11000][NDA][DETECT] [sim_c] (novice) missed [zone_mine_thermal_weak1] (roll 3 <= 15%)
[10:00:10.000] [15000][NDA][DAMAGE] [sim_a] (novice walking) walked into [zone_mine_thermal_weak1] hp=1.00
[10:00:12.000] [17000][NDA][DAMAGE] [sim_a] (novice walking) walked into [zone_mine_thermal_weak1] hp=0.90
[10:00:13.000] [18000][NDA][PUSH_THROUGH] [sim_a] sprinting through (in contact, single)
[10:00:15.000] [20000][NDA][DAMAGE] [sim_a] (novice running) walked into [zone_mine_thermal_weak1] hp=0.40
[10:00:16.000] [21000][NDA][DEATH] [sim_a] killer=[zone_mine_thermal_weak1] anomaly=true
[10:00:20.000] [25000][NDA][DAMAGE] [sim_d] (veteran combat) walked into [esc_zone_burning_fuzz_0001] hp=1.00 (ignored type, no avoidance)
[10:00:30.000] [35000][NDA][DAMAGE] [sim_d] (veteran combat) walked into [rostok_fireball_zone] hp=1.00 (moving)
[10:00:30.000] [35000][NDA][FLEE] [sim_d] running from [rostok_fireball_zone] (1 of 3)
[10:00:33.000] [38000][NDA][FLEE] [sim_d] stopped running from [rostok_fireball_zone] after 2.2s (clear)
[10:00:50.000] [55000][NDA][DAMAGE] [sim_d] (veteran combat) walked into [rostok_fireball_zone] hp=1.00 (moving)
[10:00:52.000] [57000][NDA][CONTACT] [sim_d] zone=[rostok_fireball_zone] dist=1.0 hits_for=0.0s hp=0.60
[10:01:10.000] [75000][NDA][DEATH] [sim_d] killer=[actor] anomaly=false
[10:01:11.000] [76000][NDA][LOOT_GUARD] [sim_b] blocked corpse 1 (inside anomaly)
[10:00:05.000] [10000][NDA][POPULATION] stalkers=4 seen=4
[10:01:30.000] [NDA][TICK_FAIL] boom
[10:01:35.000] [100000][NDA][POPULATION] stalkers=6 seen=10
[10:02:05.000] [130000][NDA][CACHE] Rebuilt: 80 anomalies on l06_rostok (skipped 1: zone_disabled=0 always=1 nopos=0 noname=0)
]]

local parsed = stats.parse(log(BASE), "2026-12-26")
t.eq(#parsed, 1, "one load is one session")
local row, enc = stats.rows(parsed[1], "staged", "first")
t.eq(row.session, "2026-12-26 10:00:00", "a session is named by when it was loaded")
t.eq(row.minutes, "2.0", "play time comes from the game clock")
t.eq(row.levels, "l06_rostok", "the level is recorded")
t.ok(row.noticed == 2 and row.noticed_untouched == 1, "missed rolls don't count, untouched stalkers do")
t.ok(row.caught == 2 and row.encounters == 3, "a gap over 10 s starts a new encounter, ignored types don't")
t.ok(row.deaths == 2 and row.anomaly_deaths == 1, "deaths split by killer")
t.ok(row.stalkers_around == "5.0" and row.stalkers_seen == 10, "head counts are averaged, stalkers seen are not")
t.eq(row.weakened_deaths, 1, "a kill soon after anomaly damage is noted")
t.ok(row.sprints == 1 and row.contact_sprints == 1 and row.contact_sprints_bad == 1, "a sprint into heavy damage is bad")
t.ok(row.runs == 1 and row.runs_clear == 1 and row.runs_nowhere == 0, "runs are counted by result")
t.ok(row.loot_blocked == 1 and row.errors == 1 and row.crashed == "no", "guard, errors and crash")
t.eq(row.damage_when_calm, "yes", "damage outside combat shows the combat-only setting was off")
t.ok(enc[1].outcome == "died" and enc[1].kind == "thermal" and enc[1].hits == 3, "the killer's encounter ends in death")
t.eq(enc[2].outcome, "unhurt", "an encounter without lost health is unhurt")
t.ok(enc[3].outcome == "hurt" and enc[3].hp_low == "0.60" and enc[3].combat == "yes", "health from contact lines counts")

local fine = stats.parse(log([[
* [10:00:00.000]  loading script _G.script
[10:00:01.000] [1000][NDA][DAMAGE] [sim_a] (novice combat) walked into [zone_mine_electric_weak1] hp=0.90
[10:00:02.000] [2000][NDA][PUSH_THROUGH] [sim_a] sprinting through (stuck in field, field)
[10:00:20.000] [20000][NDA][DAMAGE] [sim_a] (novice combat) walked into [zone_mine_electric_weak1] hp=0.30
[10:00:30.000] stack trace:
]]), "2026-12-26")
row = stats.rows(fine[1])
t.ok(row.stalkers_around == "" and row.stalkers_seen == "", "a session without head counts leaves them blank")
t.ok(row.sprints_bad == 0 and row.contact_sprints == 0, "damage long after a sprint isn't blamed on it")
t.ok(row.damage_when_calm == "" and row.crashed == "yes", "combat-only damage leaves the setting unknown")

row = stats.rows(stats.parse(log(BASE), "2026-12-23")[1])
t.ok(row.deaths == "" and row.anomaly_deaths == "", "deaths are unknown before the killer was logged")

local ghosts = stats.parse(log([[
* [10:00:00.000]  loading script _G.script
[10:00:01.000] [1000][NDA][DAMAGE] [sim_a] (expert walking) walked into [zone_mine_ghost12] hp=1.00 (ignored type, no avoidance)
[10:00:01.500] [1500][NDA][DAMAGE] [sim_b] (master walking) walked into [zone_mine_ghost12] hp=1.00 (ignored type, no avoidance)
[10:00:02.000] [2000][NDA][DEATH] [sim_a] killer=[zone_mine_ghost12] anomaly=true
[10:00:03.000] [3000][NDA][CACHE] Rebuilt: 80 anomalies on y04_pole (skipped 1: zone_disabled=0 always=1 nopos=0 noname=0)
]]), "2026-12-26")
row, enc = stats.rows(ghosts[1])
t.ok(#enc == 2 and enc[1].outcome == "died" and enc[2].outcome == "unhurt", "moving anomalies count even when logged as ignored")
t.ok(enc[1].rank == "expert" and enc[1].level == "y04_pole", "a level logged after the encounter is filled in")

local night = stats.parse(log([[
* [23:50:00.000]  loading script _G.script
[23:50:01.000] [1000][NDA][EVENT] x
* [00:10:00.000]  loading script _G.script
]]), "2026-12-31")
t.eq(night[2].id, "2027-01-01 00:10:00", "a log that passes midnight moves to the next day")

local sessions, encounters = {}, {}
t.eq(stats.merge(sessions, encounters, stats.parse(log(BASE), "2026-12-26"), "staged", 'a "b", c'), 1, "a session is added")
stats.merge(sessions, encounters, stats.parse(log(BASE), "2026-12-26"))
t.ok(#sessions == 1 and #encounters == 3, "recording the same log twice counts it once")
t.ok(sessions[1].setup == "staged" and sessions[1].note == 'a "b", c', "the setup and note are kept")
local cut = BASE:gsub("%[10:01:11.-$", "")
stats.merge(sessions, encounters, stats.parse(log(cut), "2026-12-26"))
t.eq(sessions[1].loot_blocked, 1, "a shorter copy doesn't replace a longer one")
stats.merge(sessions, encounters, night)
t.eq(#sessions, 1, "loads under a minute are left out")

local back = stats.from_csv(stats.to_csv({ "session", "setup", "note", "minutes" }, sessions))
t.ok(back[1].note == 'a "b", c' and back[1].minutes == "2.0", "commas and quotes in a note survive")

local report = stats.report(sessions, encounters)
t.ok(report:find("| Anomaly deaths per hour | 30.0 | 30.0 |", 1, true), "the rate uses play time")
t.ok(report:find("| Stalkers around on average | 5.0 | 5.0 |", 1, true), "the average head count")
t.ok(report:find("| Stalkers seen who were killed by an anomaly | 10% (1 of 10) |", 1, true), "the share of stalkers killed")
t.ok(report:find("| Anomaly deaths per 100 stalker-hours | 600.0 |", 1, true), "the rate per stalker")
sessions[2] = { session = "2026-12-25 10:00:00", setup = "", levels = "", minutes = "60.0", deaths = "9",
    anomaly_deaths = "9", note = "", errors = "0", crashed = "no", encounters = "0" }
t.ok(stats.report(sessions, encounters):find("| Stalkers seen who were killed by an anomaly | 10% (1 of 10) |", 1, true),
    "sessions without head counts don't skew it")
sessions[2] = nil
t.ok(report:find("| 2026-12-26 | 0.0 | 90.0 | 67% (2 of 3) | 1 | 30.0 | 50% (1 of 2) | 100% (1 of 1) |", 1, true), "the day table")
t.ok(report:find("| thermal | 1 | 0% (0 of 1) | 0% (0 of 1) | 100% (1 of 1) |", 1, true), "results by anomaly type")

t.done()
