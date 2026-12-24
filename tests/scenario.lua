
local function run(H, opts)
    opts = opts or {}
    local vec, MOVE = H.vec, H.move

    local settings = {
        mod_enabled = true, debug_mode = true, verbose_debug = true,
        bubble_enabled = false, combat_only_damage = false,
        walking_immunity = false, standing_immunity = false, safe_grace_period = 0,
        engine_avoidance = true, anomaly_memory_decay = 60, shared_squad_memory = true,
        npc_stuck_timeout = 40, debug_death_news = true, debug_death_map_spot = true,
        rank_master_miss_chance = 0,
    }
    for k, v in pairs(opts.settings or {}) do settings[k] = v end

    local w = H.new({ prefix = opts.prefix, scripts = opts.scripts, settings = settings })
    math.randomseed(opts.seed or 12345)

    local function api(label, ...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        w.log[#w.log + 1] = "API " .. label .. " -> " .. table.concat(parts, ", ")
    end

    w:actor(vec(0, 0, 0))

    local g1 = w:anomaly({ id = 501, name = "zone_mine_gravitational_weak_01", pos = vec(20, 0, 0), rtype = 2 })
    local e1 = w:anomaly({ id = 502, name = "zone_mine_electric_weak_02", section = "zone_mine_electric_weak",
        pos = vec(40, 0, 0), radius = 2.5, rtype = 3 })
    local g2 = w:anomaly({ id = 503, name = "zone_mine_gravitational_strong_03",
        section = "zone_mine_gravitational_strong", pos = vec(60, 0, 0) })
    local fuzz = w:anomaly({ id = 504, name = "esc_zone_burning_fuzz_0000", section = "zone_burning_fuzz",
        pos = vec(22, 0, 5), rtype = 2 })
    w:anomaly({ id = 505, name = "zone_mine_acidic_weak_04", section = "zone_mine_acidic_weak",
        pos = vec(45, 0, 8), enabled = false })
    w:anomaly({ id = 506, name = "zone_mine_thermal_weak_05", section = "zone_mine_thermal_weak", pos = vec(100, 0, 0) })
    w:anomaly({ id = 507, name = "zone_mine_thermal_weak_06", section = "zone_mine_thermal_weak", pos = vec(106, 0, 0) })
    w:anomaly({ id = 508, name = "zone_mine_thermal_weak_07", section = "zone_mine_thermal_weak", pos = vec(103, 0, 6) })
    local shapeless = w:anomaly({ id = 509, name = "zone_mine_acidic_weak_08", section = "zone_mine_acidic_weak", pos = vec(150, 0, 0) })
    shapeless.inside = false

    local walker = w:npc({ id = 101, name = "walker", pos = vec(0, 0, 1), rank = "novice" })
    local mate = w:npc({ id = 102, name = "mate", pos = vec(-4, 0, 1), rank = "experienced" })
    w:squad("alpha", { walker, mate })

    local fighter = w:npc({ id = 103, name = "fighter", pos = vec(40, 0, 1), community = "bandit",
        rank = "trainee", move = MOVE.run })
    fighter._enemy = {}
    fighter._inside = true
    fighter._visual = "actors\\stalker_bandit\\stalker_novice"
    w.outfits.stalker_novice = { "novice_outfit" }
    w.params["novice_outfit|shock_protection"] = 0.4

    local stuck = w:npc({ id = 104, name = "stuck", pos = vec(92, 0, 3), rank = "veteran" })
    local story = w:npc({ id = 105, name = "story", pos = vec(58, 0, 6) })
    w.story[105] = "esc_story_guy"
    local companion = w:npc({ id = 106, name = "companion", pos = vec(56, 0, -6), info = { "npcx_is_companion" } })
    local camper = w:npc({ id = 107, name = "camper", pos = vec(64, 0, 6), scheme = "camper", move = MOVE.stand })
    local monolith = w:npc({ id = 108, name = "monolith", pos = vec(38, 0, 6), community = "monolith" })
    local downed = w:npc({ id = 109, name = "downed", pos = vec(41, 0, 0), community = "army", rank = "expert" })
    downed._wounded = true
    downed._inside = true
    local master = w:npc({ id = 110, name = "master", pos = vec(16, 0, -5), rank = "master" })
    local victim = w:npc({ id = 111, name = "victim", pos = vec(60, 0, 1), community = "dolg", rank = "professional" })
    victim._inside = true
    local parked = w:npc({ id = 112, name = "parked", pos = vec(20, 0, 1), community = "csky", move = MOVE.stand })
    parked._target_move = MOVE.stand
    parked._inside = true
    local far = w:npc({ id = 113, name = "far", pos = vec(400, 0, 0) })
    local trader = w:npc({ id = 114, name = "trader", pos = vec(18, 0, 4) })
    trader._trader = true
    local roamer = w:npc({ id = 116, name = "roamer", pos = vec(20, 0, 10), rank = "master" })
    local blind = w:npc({ id = 117, name = "blind", pos = vec(150, 0, 6), rank = "master" })
    blind._inside = true

    local main = w:mod("main")

    local function touch(zone, npc)
        local flags = {}
        w:fire("anomaly_on_before_activate", zone, npc, flags)
        api("touch " .. zone:name() .. " " .. npc:name(), flags.ret_value)
    end

    local function hit(zone, npc, power)
        local shit = { draftsman = zone, power = power, type = w.G.hit.shock }
        w:fire("npc_on_before_hit", npc, shit, 0, {})
        api("hit " .. npc:name(), string.format("%.3f", shit.power))
    end

    main.on_game_start()
    w:fire("on_game_load")
    w:fire("actor_on_first_update")

    for tick = 1, 160 do
        if tick == 4 then roamer._pos = vec(40, 0, 28) end
        if tick == 11 then roamer._pos = vec(20, 0, 300) end
        if tick == 48 then roamer._pos = vec(20, 0, 12) end
        if tick == 30 then stuck._wounded = true end
        if tick == 32 then stuck._wounded = false end
        if tick == 12 then blind._inside = false end
        walker._pos = vec(math.min(tick * 3, 19.5), 0, 1)
        mate._pos = vec(math.min(tick * 3 - 4, 14), 0, 1)

        if tick >= 7 and tick <= 9 then touch(g1, walker) end
        if tick == 8 then touch(fuzz, walker) end
        if tick >= 2 and tick <= 12 then
            touch(e1, fighter)
            hit(e1, fighter, 0.5)
        end
        if tick == 13 then
            fighter._pos = vec(40, 0, 12)
            fighter._inside = false
        end
        if tick >= 3 and tick <= 14 then touch(e1, downed) end
        if tick == 15 then downed._wounded = false end
        if tick >= 15 and tick <= 22 then touch(e1, downed) end
        if tick == 23 then
            downed._pos = vec(41, 0, 15)
            downed._inside = false
        end
        if tick == 4 then touch(g2, victim) end
        if tick == 5 then
            victim._alive = false
            w:fire("npc_on_hit_callback", victim, 1, vec(), g2, "from_death_callback")
        end
        if tick >= 4 and tick <= 9 then touch(g1, parked) end
        if tick == 6 then touch(g2, story) end
        if tick == 6 then touch(g2, companion) end
        if tick == 6 then touch(e1, monolith) end
        if tick == 10 then touch(fuzz, master) end

        if tick == 18 then
            w.settings.show_debug_anomalies = true
            w:fire("on_option_change")
        end
        if tick == 20 then
            w.settings.show_debug_anomalies = false
            w:fire("on_option_change")
        end
        if tick == 24 then w.surge = true end
        if tick == 26 then
            w.settings.active_during_surge = true
            touch(g1, walker)
        end
        if tick == 28 then
            w.surge = false
            w:fire("actor_on_interaction", "anomalies", nil, "emission_end")
        end
        if tick == 30 then
            w.psi_storm = true
            api("surge_started", main.surge_started())
        end
        if tick == 31 then
            w.psi_storm = false
            w:fire("actor_on_interaction", "anomalies", nil, "psi_storm_end")
        end
        if tick == 33 then
            w.settings.mod_enabled = false
            w:fire("on_option_change")
        end
        if tick == 35 then
            w.settings.mod_enabled = true
            w:fire("on_option_change")
        end
        if tick == 37 then
            w.settings.legacy_anomaly_ignores = false
            w.settings.cleanup_map_markers = true
            w:fire("on_option_change")
            w.settings.cleanup_map_markers = false
        end
        if tick == 39 then
            w:fire("npc_on_net_destroy", mate)
            w.objects[102] = nil
            w.G.db.OnlineStalkers[102] = nil
            w:fire("npc_on_net_destroy", 9999)
            local fresh = w:npc({ id = 115, name = "fresh", pos = vec(30, 0, 2), rank = "legend" })
            w:fire("npc_on_net_spawn", fresh)
        end
        if tick == 41 then
            api("in_anomaly center", main.is_position_in_anomaly(vec(20, 0, 0)))
            api("in_anomaly shape", main.is_position_in_anomaly(vec(23.5, 0, 0), 4, 1.0))
            api("in_anomaly far", main.is_position_in_anomaly(vec(300, 0, 0), 4, 1.0))
            api("in_anomaly nil", main.is_position_in_anomaly(nil))
            api("push_through stuck", main.is_npc_in_push_through(104))
            api("push_through walker", main.is_npc_in_push_through(101))
            api("push_through nil", main.is_npc_in_push_through(nil))
            api("debug", main.is_debug_enabled())
            api("miss walker", main.get_rank_miss_chance(walker))
            api("miss master", main.get_rank_miss_chance(master))
            api("dmg", main.get_npc_anomaly_damage(fighter, w.G.hit.shock, 1))
            api("dmg no outfit", main.get_npc_anomaly_damage(walker, w.G.hit.shock, 1))
            main.invalidate_anomaly_cache()
            main.rebuild_anomaly_cache_now()
            main.show_debug_anomaly_markers()
            main.hide_debug_anomaly_markers()
        end
        if tick == 44 then
            w.level_name = "l08u_brainlab"
        end
        if tick == 46 then
            w.level_name = "l01_escape"
        end
        if tick == 50 then
            w:fire("on_level_changing")
            w:fire("on_game_load")
        end

        w:advance(2000)
    end

    w.far = far
    return w
end

return run
