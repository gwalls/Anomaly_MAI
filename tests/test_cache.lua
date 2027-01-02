local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("cache")
local vec = H.vec

local function world(settings)
    local w = H.new({ settings = settings })
    w.wall = w:anomaly({ id = 1, name = "zone_mine_gravitational_weak_01", pos = vec(10, 0, 0), rtype = 2 })
    w.loose = w:anomaly({ id = 2, name = "zone_mine_electric_weak_02", section = "zone_mine_electric_weak",
        pos = vec(30, 0, 0), rtype = 3 })
    w.fuzz = w:anomaly({ id = 3, name = "esc_zone_burning_fuzz_0000", pos = vec(12, 0, 0), rtype = 2 })
    w.off = w:anomaly({ id = 4, name = "zone_mine_acidic_weak_04", pos = vec(50, 0, 0), enabled = false })
    return w, w:mod("cache")
end

local function names(list)
    local out = {}
    for i = 1, #list do out[i] = list[i].name end
    return table.concat(out, ",")
end

do
    local w, cache = world()
    local list = cache.get_anomalies()
    cache.rebuild_anomaly_cache()
    t.eq(#list, 2, "only active, non-ignored zones are cached")
    t.eq(w.wall:get_restrictor_type(), 0, "a type 2 wall is retyped to 0")
    t.eq(w.loose:get_restrictor_type(), 0, "a cached type 3 zone is retyped to 0")
    t.eq(w.fuzz:get_restrictor_type(), 0, "an ignored zone still loses its type 2 wall")
    t.eq(w.off:get_restrictor_type(), 0, "a disabled zone is left alone")
    t.ok(cache.is_cache_valid(), "cache is valid after a rebuild")
    cache.rebuild_anomaly_cache()
    t.ok(cache.get_anomalies() == list and #list == 2, "a rebuild refills the same table")

    cache.invalidate_cache()
    t.ok(not cache.is_cache_valid(), "invalidate marks the cache stale")
    w.off._enabled = true
    cache.ensure_cache()
    t.eq(#cache.get_anomalies(), 3, "ensure_cache rebuilds a stale cache")

    w.off._enabled = false
    w:advance(1000)
    cache.ensure_cache()
    t.eq(#cache.get_anomalies(), 3, "no rebuild before the refresh interval")
    w:advance(1500)
    cache.ensure_cache()
    t.eq(#cache.get_anomalies(), 2, "rebuild once the refresh interval has passed")
end

do
    local w, cache = world({ clear_avoid_restrictors = false })
    cache.rebuild_anomaly_cache()
    t.eq(w.wall:get_restrictor_type(), 2, "walls stay when clearing them is switched off")
    t.eq(w.loose:get_restrictor_type(), 0, "type 3 is still registered so it can be named")
end

do
    local w, cache = world()
    t.eq(cache.is_always_skip_anomaly("esc_zone_burning_fuzz_0000"), true, "burning fuzz is ignored")
    t.eq(cache.is_always_skip_anomaly("zone_mine_electric_weak_02"), false, "a mine is not ignored")
    for _, name in ipairs({ "zone_mine_net44802", "zone_mine_cdf1", "zone_mine_sloth1" }) do
        t.eq(cache.is_always_skip_anomaly(name), false, name .. " is not ignored")
    end
    t.eq(cache.is_always_skip_anomaly("zone_mine_ghost2797"), true, "a ghost is not routed around")
    t.eq(cache.is_always_skip_anomaly(nil), true, "a zone with no name is skipped")
    local legacy = w.G.zz_nda_anomalies_settings.nda_legacy_ignore_anom[1]
    t.eq(cache.is_always_skip_anomaly(legacy), true, "legacy entries are ignored by default")
    w.settings.legacy_anomaly_ignores = false
    t.eq(cache.is_always_skip_anomaly(legacy), true, "the lists are memoized")
    cache.reset_ignore_lists()
    t.eq(cache.is_always_skip_anomaly(legacy), false, "legacy entries are managed once the toggle is off")
end

do
    local w, cache = world()
    cache.rebuild_anomaly_cache()
    t.eq(names(cache.get_nearby_anomalies(vec(28, 0, 0), 30)),
        "zone_mine_electric_weak_02,zone_mine_gravitational_weak_01", "nearby zones come closest first")
    t.eq(#cache.get_nearby_anomalies(vec(28, 0, 0), 5), 1, "the radius limits the result")
    t.eq(#cache.get_nearby_anomalies(nil, 30), 0, "no position, no result")

    local anom = cache.get_anomalies()[1]
    local zone = w.objects[anom.id]
    local edge = vec(zone._pos.x + 3.5, 0, 0)
    local inside, exact = cache.zone_contains(anom, edge, 1.0, 4)
    t.ok(inside == true and exact == true, "within the margin of the shape counts as inside")
    inside, exact = cache.zone_contains(anom, vec(zone._pos.x + 4.5, 0, 0), 1.0, 10)
    t.ok(inside == false and exact == true, "the shape wins over the fallback distance")
    zone.inside = false
    inside, exact = cache.zone_contains(anom, edge, 1.0, 4)
    t.ok(inside == true and exact == false, "falls back to distance when the shape cannot be tested")
    inside = cache.zone_contains(anom, vec(zone._pos.x + 4.5, 0, 0), 1.0, 4)
    t.eq(inside, false, "the fallback uses the given distance")
    zone.inside = nil

    t.eq(cache.is_position_in_anomaly(vec(10, 0, 4)), true, "default radius is 5 from the centre")
    t.eq(cache.is_position_in_anomaly(vec(10, 0, 6)), false, "outside the default radius")
    t.eq(cache.is_position_in_anomaly(vec(10, 0, 3.8), 2, 1.0), true, "margin mode tests the shape")
    t.eq(cache.is_position_in_anomaly(vec(10, 0, 4.2), 8, 1.0), false, "margin mode ignores the radius when the shape answers")
    t.eq(cache.is_position_in_anomaly(nil), false, "no position is never inside")
end

do
    local w, cache = world({ cache_rebuild_delay = 2.5 })
    cache.rebuild_anomaly_cache()
    cache.schedule_cache_rebuild("test")
    t.ok(cache.is_cache_valid(), "a scheduled rebuild waits for its delay")
    w:advance(3000)
    t.ok(not cache.is_cache_valid(), "the cache is invalidated after the delay")
    cache.rebuild_anomaly_cache()
    w.settings.cache_rebuild_delay = 0
    cache.schedule_cache_rebuild("test")
    t.ok(not cache.is_cache_valid(), "a zero delay invalidates at once")
end

do
    local w, cache = world()
    local toggle = function() end
    w.G.aaaa_script_fixes_mp = { anomaly_restrictor_update = toggle }
    w.G.RegisterScriptCallback("actor_on_update", toggle)
    cache.rebuild_anomaly_cache()
    t.eq(#w.callbacks.actor_on_update, 0, "the engine restrictor toggle is unregistered")
    t.eq(w:count("engine mutant restrictor toggle switched off"), 1, "and reported once")
    cache.rebuild_anomaly_cache()
    t.eq(w:count("engine mutant restrictor toggle switched off"), 1, "not reported again")
end

do
    local w, cache = world({ show_debug_anomalies = true, debug_mode = true })
    w:mod("core").update_mcm_cache()
    cache.ensure_cache()
    w:advance(600)
    t.eq(w:count("Refreshed 2 anomaly markers"), 1, "a rebuild refreshes the debug markers when they are shown")
end

do
    local w = H.new({ settings = { debug_mode = true } })
    w:mod("core").update_mcm_cache()
    local cache = w:mod("cache")
    local still = w:anomaly({ id = 1, name = "zone_still", pos = H.vec(0, 0, 0) })
    local rover = w:anomaly({ id = 2, name = "zone_rover", pos = H.vec(50, 0, 0) })
    local jumper = w:anomaly({ id = 3, name = "zone_jumper", pos = H.vec(90, 0, 0) })
    for i = 1, 3 do
        rover._pos = H.vec(50 + i, 0, 0)
        jumper._pos = H.vec(90 + i * 40, 0, 0)
        cache.rebuild_anomaly_cache()
    end
    t.eq(cache.is_moving_anomaly("zone_rover", "zone_x"), true, "a zone seen travelling is moving")
    t.eq(w:count("zone_rover%] is a moving anomaly"), 1, "and is logged once")
    t.eq(cache.is_moving_anomaly("zone_still", "zone_x"), false, "a zone that stays put is not")
    t.eq(cache.is_moving_anomaly("zone_jumper", "zone_x"), false, "nor is one that was moved elsewhere")
    for _, section in ipairs({ "zone_mine_ghost", "zone_mine_sphere", "zone_mine_point", "zone_mine_umbra", "fireball_zone" }) do
        t.eq(cache.is_moving_anomaly("new", section), true, section .. " is known to move")
    end
    w.level_name = "l02_garbage"
    cache.rebuild_anomaly_cache()
    t.eq(cache.is_moving_anomaly("zone_rover", "zone_x"), false, "a new level starts over")
end

t.done()
