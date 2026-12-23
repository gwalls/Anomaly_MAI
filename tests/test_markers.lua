local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("markers")
local vec = H.vec

local w = H.new({ settings = { debug_mode = true } })
w:actor()
w:anomaly({ id = 1, name = "zone_mine_gravitational_weak_01", pos = vec(10, 0, 0) })
w:anomaly({ id = 2, name = "zone_mine_electric_weak_02", pos = vec(30, 0, 0) })
w:mod("core").update_mcm_cache()
local markers = w:mod("markers")

markers.show_debug_anomaly_markers()
t.ok(w.spots["1:anomaly_disabled"] and w.spots["2:anomaly_disabled"], "show marks every cached anomaly")
t.eq(w:count("Showing 2 anomaly markers"), 1, "show reports the count")

markers.hide_debug_anomaly_markers()
t.ok(not w.spots["1:anomaly_disabled"] and not w.spots["2:anomaly_disabled"], "hide removes them")
t.eq(w:count("Removed 2 anomaly markers"), 1, "hide reports the count")

markers.schedule_refresh()
w:advance(600)
t.ok(not w.spots["1:anomaly_disabled"], "a refresh does nothing while markers are hidden")
w.settings.show_debug_anomalies = true
w:mod("core").update_mcm_cache()
markers.schedule_refresh()
w:advance(600)
t.ok(w.spots["1:anomaly_disabled"] and w.spots["2:anomaly_disabled"], "a refresh redraws them when shown")

local corpse = w:npc({ id = 50, name = "corpse", alive = false })
markers.mark_anomaly_death_spot(corpse, { section = "zone_mine_electric_weak" })
t.ok(not w.spots["50:red_location"], "no death spot unless the option is on")
w.settings.debug_death_map_spot = true
markers.mark_anomaly_death_spot(corpse, { section = "zone_mine_electric_weak" })
t.ok(w.spots["50:red_location"], "death spot is added when the option is on")
w:advance(299000)
t.ok(w.spots["50:red_location"], "death spot is still there before five minutes")
w:advance(2000)
t.ok(not w.spots["50:red_location"], "death spot expires after five minutes")

markers.mark_anomaly_death_spot(corpse, { section = "zone_mine_electric_weak" })
t.eq(markers.cleanup_old_map_markers(), 3, "cleanup removes debug and death markers")
t.eq(next(w.spots), nil, "no markers are left")
t.eq(markers.cleanup_old_map_markers(), 0, "a second cleanup finds nothing")

t.done()
