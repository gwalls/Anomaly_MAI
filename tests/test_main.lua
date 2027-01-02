local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("main")
local vec = H.vec

local function setup(settings)
    local s = { debug_mode = true, rank_master_miss_chance = 0, bubble_enabled = false }
    for k, v in pairs(settings or {}) do s[k] = v end
    local w = H.new({ settings = s })
    w:actor(vec(0, 0, 0))
    w:anomaly({ id = 1, name = "zone_near", pos = vec(10, 0, 0) })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master" })
    local main = w:mod("main")
    main.on_game_start()
    return w, main, npc
end

do
    local w, main = setup()
    for _, name in ipairs({ "on_option_change", "npc_on_net_destroy", "npc_on_net_spawn",
        "anomaly_on_before_activate", "npc_on_before_hit", "npc_on_hit_callback", "npc_on_update", "actor_on_interaction", "on_game_load",
        "actor_on_first_update", "on_level_changing" }) do
        t.eq(w.callbacks[name] and #w.callbacks[name], 1, "registers " .. name)
    end
    t.eq(w:count("NDA v3.0 loaded %- enabled=true, debug=true"), 1, "reports its state on start")

    t.ok(main.is_debug_enabled == w:mod("core").is_debug_enabled, "is_debug_enabled is still on main")
    t.ok(main.surge_started == w:mod("core").surge_started, "surge_started is still on main")
    t.ok(main.get_rank_miss_chance == w:mod("npc").get_rank_miss_chance, "get_rank_miss_chance is still on main")
    t.ok(main.get_npc_anomaly_damage == w:mod("damage").get_npc_anomaly_damage, "get_npc_anomaly_damage is on main")
    t.ok(main.is_position_in_anomaly == w:mod("cache").is_position_in_anomaly, "is_position_in_anomaly is still on main")
    t.ok(main.show_debug_anomaly_markers == w:mod("markers").show_debug_anomaly_markers, "marker functions are still on main")
end

do
    local w, main, npc = setup()
    w:fire("on_game_load")
    w:fire("actor_on_first_update")
    t.eq(w:count("exec_console_cmd%(ai_die_in_anomaly 0%)"), 2, "engine anomaly deaths are switched off on load")
    t.eq(npc:in_restrictions(), "", "nothing happens before the first tick")
    w:advance(2000)
    t.eq(npc:in_restrictions(), "zone_near", "the first tick runs two seconds after load")
    t.eq(main.is_position_in_anomaly(vec(10, 0, 0)), true, "the cache is built by the tick")

    w:advance(6000)
    t.eq(w:count("TICK_FAIL"), 0, "ticks run without errors")
    t.ok(w.events["nda_periodic/nda_tick"] ~= nil, "the tick keeps rescheduling itself")

    local state = w:mod("state").npc_state
    t.eq(main.is_npc_in_push_through(10), false, "not in push-through")
    state[10].push_through = true
    t.eq(main.is_npc_in_push_through(10), true, "push-through is visible to other scripts")
    t.eq(main.is_npc_in_push_through(nil), false, "nil id is safe")
    state[10].push_through = nil

    w:fire("npc_on_net_destroy", npc)
    t.eq(state[10], nil, "going offline drops the NPC's state")
    t.eq(npc:in_restrictions(), "", "and its restrictions")
    state[77] = {}
    w:fire("npc_on_net_destroy", 77)
    t.eq(state[77], nil, "a bare id is accepted too")
end

do
    local w, main, npc = setup()
    w:fire("on_game_load")
    w:advance(2000)
    w.settings.mod_enabled = false
    w:fire("on_option_change")
    t.eq(npc:in_restrictions(), "", "switching the mod off clears restrictions")
    t.eq(npc._feel, false, "and feel")
    t.eq(npc._damage, false, "and the damage flag")
    w:clear_log()
    w:advance(6000)
    t.eq(w:count("add_restrictions"), 0, "the tick does nothing while the mod is off")
    w.settings.mod_enabled = true
    w:fire("on_option_change")
    w:advance(2000)
    t.eq(npc:in_restrictions(), "zone_near", "and resumes when it is switched back on")
end

do
    local w, main, npc = setup()
    w.level_name = "l08u_brainlab"
    w:fire("on_game_load")
    w:advance(4000)
    t.eq(npc:in_restrictions(), "", "ignored levels are skipped")
    local fresh = w:npc({ id = 11, name = "fresh" })
    w:fire("npc_on_net_spawn", fresh)
    t.eq(fresh._damage, nil, "a spawn on an ignored level is left alone")
    w.level_name = "l01_escape"
    w:fire("npc_on_net_spawn", fresh)
    t.eq(fresh._damage, false, "a spawn elsewhere gets its damage flag set")
end

do
    local w, main, npc = setup()
    w:fire("on_game_load")
    w.surge = true
    w:advance(4000)
    t.eq(npc:in_restrictions(), "", "paused during an emission")
    w.settings.active_during_surge = true
    w:advance(2000)
    t.eq(npc:in_restrictions(), "zone_near", "unless told to stay active")
end

do
    local w, main, npc = setup({ bubble_enabled = true, bubble_radius = 50, restrictions_ignore_radius = false })
    local far = w:npc({ id = 11, name = "far", pos = vec(100, 0, 0), rank = "master" })
    w:anomaly({ id = 2, name = "zone_far", pos = vec(105, 0, 0) })
    far._damage = true
    w:fire("on_game_load")
    w:advance(2000)
    t.eq(npc:in_restrictions(), "zone_near", "inside the bubble is managed")
    t.eq(far:in_restrictions(), "", "outside the bubble is not routed")
    t.eq(far._damage, false, "and has its damage flag switched off")
    w.settings.restrictions_ignore_radius = true
    w:advance(2000)
    t.eq(far:in_restrictions(), "zone_far", "routing can ignore the bubble")
    w:advance(100000)
    t.eq(w:count("far add_restrictions"), 1, "avoidance outside the bubble is not rebuilt every tick")
    t.eq(w:count("%[far%] sprinting through"), 1, "a stuck stalker outside the bubble runs through")
    t.eq(far._damage, false, "and still takes no damage")
end

do
    local w, main, npc = setup()
    w:fire("on_game_load")
    w:advance(2000)
    local state = w:mod("state").npc_state
    t.ok(state[10] ~= nil, "state exists after a tick")
    w:fire("on_level_changing")
    t.eq(next(state), nil, "a level change drops all state")
    t.eq(w.events["nda_periodic/nda_tick"], nil, "and stops the tick")

    main.invalidate_anomaly_cache()
    t.eq(w:mod("cache").is_cache_valid(), false, "the cache can be invalidated from outside")
    main.rebuild_anomaly_cache_now()
    t.eq(w:mod("cache").is_cache_valid(), true, "and rebuilt on demand")

    w.settings.cache_rebuild_delay = 0
    w:fire("actor_on_interaction", "anomalies", nil, "emission_end")
    t.eq(w:mod("cache").is_cache_valid(), false, "the end of an emission invalidates the cache")
    main.rebuild_anomaly_cache_now()
    w:fire("actor_on_interaction", "other", nil, "emission_end")
    t.eq(w:mod("cache").is_cache_valid(), true, "other interactions do not")
end

do
    local w, main, npc = setup()
    w:npc({ id = 11, name = "other", pos = vec(50, 0, 0), rank = "master" })
    w:fire("on_game_load")
    w:advance(2000)
    t.eq(w:count("%[POPULATION%] stalkers=2 seen=2"), 1, "the first tick logs how many stalkers are around")
    w:advance(56000)
    t.eq(w:count("%[POPULATION%]"), 1, "and stays quiet for a minute")
    w.G.db.OnlineStalkers[11] = nil
    w:npc({ id = 12, name = "third", pos = vec(50, 0, 0), rank = "master" })
    w:npc({ id = 13, name = "corpse", pos = vec(50, 0, 0), rank = "master" }).alive = function() return false end
    w:advance(4000)
    t.eq(w:count("%[POPULATION%] stalkers=2 seen=3"), 1, "stalkers who left still count as seen, corpses don't")
    w:clear_log()
    w:fire("on_game_load")
    w:advance(2000)
    t.eq(w:count("%[POPULATION%] stalkers=2 seen=2"), 1, "a load starts the count again")
    w.settings.debug_mode = false
    w:fire("on_option_change")
    w:clear_log()
    w:advance(120000)
    t.eq(w:count("%[POPULATION%]"), 0, "nothing is logged with debug mode off")
end

do
    local w, main = setup()
    w:fire("on_game_load")
    w.G.db.OnlineStalkers[99] = setmetatable({}, { __index = function() error("broken object") end })
    w:advance(2000)
    t.ok(w.events["nda_periodic/nda_tick"] ~= nil, "a failing tick still reschedules")
end

t.done()
