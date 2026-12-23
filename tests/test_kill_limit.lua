local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("kill_limit")

local w = H.new()
local kills = w:mod("kill_limit")

local n, kept = kills.prune_count(nil, 100000)
t.ok(n == 0 and kept == nil, "an empty list counts zero")
local list = { 10000, 50000, 90000 }
n, kept = kills.prune_count(list, 100000)
t.ok(n == 2 and kept ~= list and kept[1] == 50000, "stamps older than a minute are dropped")
list = { 50000, 90000 }
n, kept = kills.prune_count(list, 100000)
t.ok(n == 2 and kept == list, "a fresh list is returned as is")
n, kept = kills.prune_count({ 10000 }, 100000)
t.ok(n == 0 and kept == nil, "nothing left returns nil")

t.eq(kills.kill_cap_reached("stalker", "novice", 100000), false, "no kills, no cap")
kills.record_anomaly_kill("stalker", "novice", 100000)
kills.record_anomaly_kill("bandit", "unknown", 101000)
t.eq(kills.kill_cap_reached("dolg", "veteran", 102000), false, "two kills are under the default cap of three")
kills.record_anomaly_kill("bandit", nil, 102000)
local capped, which = kills.kill_cap_reached("dolg", "veteran", 103000)
t.ok(capped == true and which == "global", "the third kill reaches the global cap")
t.eq(kills.kill_cap_reached("dolg", "veteran", 161000), false, "the cap frees up as the window rolls")

w.settings.kill_cap_global = 0
w.settings.kill_cap_faction_bandit = 2
capped, which = kills.kill_cap_reached("bandit", "veteran", 103000)
t.ok(capped == true and which == "faction", "faction cap")
t.eq(kills.kill_cap_reached("stalker", "veteran", 103000), false, "other factions are not capped")

w.settings.kill_cap_faction_bandit = 0
w.settings.kill_cap_rank_novice = 3
capped, which = kills.kill_cap_reached("dolg", "novice", 103000)
t.ok(capped == true and which == "rank", "a kill with no rank counts as novice")

w.settings.kill_rate_limit = false
t.eq(kills.kill_cap_reached("dolg", "novice", 103000), false, "the master toggle switches every cap off")
w.settings.kill_rate_limit = true

kills.reset()
t.eq(kills.kill_cap_reached("dolg", "novice", 103000), false, "reset drops the logs")

t.done()
