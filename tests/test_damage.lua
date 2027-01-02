local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("damage")
local vec, MOVE = H.vec, H.move

local function reason(damage, npc)
    local enabled, why = damage.should_enable_anomaly_damage(npc)
    return tostring(enabled) .. ":" .. tostring(why)
end

do
    local w = H.new()
    local damage = w:mod("damage")
    local plain = w:npc({ id = 10 })
    local dead = w:npc({ id = 11, alive = false })
    local monolith = w:npc({ id = 12, community = "monolith" })
    local story = w:npc({ id = 13 })
    w.story[13] = "esc_someone"
    local companion = w:npc({ id = 14, info = { "npcx_is_companion" } })

    t.eq(reason(damage, dead), "false:invalid", "a dead stalker takes no damage decision")
    t.eq(reason(damage, monolith), "false:mcm_monolith_no_damage", "monolith is exempt by default")
    t.eq(reason(damage, story), "false:ignore_npc", "a story NPC is exempt")
    t.eq(reason(damage, companion), "false:companion", "a companion is exempt")
    t.eq(reason(damage, plain), "false:not_in_combat", "out of combat is exempt by default")
    plain._enemy = {}
    t.eq(reason(damage, plain), "true:normal", "in combat takes damage")
    plain._enemy = nil

    w.settings.combat_only_damage = false
    plain._move = MOVE.walk
    t.eq(reason(damage, plain), "false:safe_immune", "walking is immune with combat-only off")
    plain._move = MOVE.run
    t.eq(reason(damage, plain), "false:safe_grace", "running keeps a grace window after walking")
    w:advance(11000)
    t.eq(reason(damage, plain), "true:normal", "the grace window ends")

    plain._rank = "master"
    w.settings.rank_master_miss_chance = 0
    t.eq(reason(damage, plain), "false:immune_zero_miss", "a zero miss chance is immune")
    w.settings.immune_zero_miss_chance = false
    t.eq(reason(damage, plain), "true:normal", "unless that option is off")

    local kills = w:mod("kill_limit")
    for _ = 1, 3 do kills.record_anomaly_kill("bandit", "novice", w.now) end
    t.eq(reason(damage, plain), "false:kill_cap_global", "the kill cap protects everyone")
    kills.reset()

    damage.configure_npc_anomaly_interaction(plain)
    t.eq(plain._damage, true, "configure switches the engine damage flag on")
    damage.configure_npc_anomaly_interaction(monolith)
    t.eq(monolith._damage, false, "and off for an exempt NPC")
end

do
    local w = H.new({ settings = { combat_only_damage = false, walking_immunity = false, debug_mode = true } })
    w:mod("core").update_mcm_cache()
    local damage, state = w:mod("damage"), w:mod("state").npc_state
    local zone = w:anomaly({ id = 1, name = "zone_mine_electric_weak_02", section = "zone_mine_electric_weak" })
    local fuzz = w:anomaly({ id = 2, name = "esc_zone_burning_fuzz_0000", section = "zone_burning_fuzz" })
    local plain = w:npc({ id = 10, name = "plain", pos = vec(1, 0, 0) })
    local corpse = w:npc({ id = 11, alive = false })
    local monolith = w:npc({ id = 12, community = "monolith" })

    local flags = {}
    damage.on_anomaly_before_activate(zone, corpse, flags)
    t.eq(flags.ret_value, false, "a corpse does not set the zone off")
    t.eq(state[11], nil, "and is not tracked")

    flags = {}
    damage.on_anomaly_before_activate(zone, monolith, flags)
    t.eq(flags.ret_value, false, "an exempt NPC does not set the zone off")

    flags = {}
    damage.on_anomaly_before_activate(fuzz, plain, flags)
    t.eq(flags.ret_value, nil, "an ignored zone still fires")
    t.eq(state[10], nil, "an ignored zone is not a contact")
    t.eq(w:count("ignored type, no avoidance"), 1, "and its log line is tagged")

    damage.on_anomaly_before_activate(zone, plain, {})
    t.eq(state[10].took_damage, true, "a managed zone is a contact")
    t.eq(state[10].last_anomaly.name, "zone_mine_electric_weak_02", "and becomes the last anomaly")
    t.eq(state[10].last_anomaly.community, "stalker", "with the victim's faction")
    damage.on_anomaly_before_activate(fuzz, plain, {})
    t.eq(state[10].last_anomaly.name, "zone_mine_electric_weak_02", "a contact is not overwritten by an ignored zone")

    state[10] = nil
    w.surge = true
    damage.on_anomaly_before_activate(zone, plain, {})
    t.eq(state[10], nil, "nothing is tracked while paused for an emission")
    w.surge = false

    w.settings.mod_enabled = false
    w:mod("core").update_mcm_cache()
    flags = {}
    damage.on_anomaly_before_activate(zone, corpse, flags)
    t.eq(flags.ret_value, nil, "nothing happens while the mod is off")
end


do
    local w = H.new({ settings = { combat_only_damage = false, walking_immunity = false, debug_mode = true } })
    w:mod("core").update_mcm_cache()
    local damage, state = w:mod("damage"), w:mod("state").npc_state
    local ghost = w:anomaly({ id = 1, name = "zone_mine_ghost2797", section = "zone_mine_ghost" })
    local sphere = w:anomaly({ id = 2, name = "zone_mine_sphere11", section = "zone_mine_sphere" })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(1, 0, 0) })
    local fighter = w:npc({ id = 11, name = "fighter", pos = vec(1, 0, 0), enemy = {} })
    local flags = {}

    damage.on_anomaly_before_activate(ghost, npc, flags)
    t.eq(flags.ret_value, nil, "a ghost still hurts")
    t.eq(state[10].flee.zone_name, "zone_mine_ghost2797", "and its victim runs")
    t.eq(state[10].took_damage, nil, "instead of being treated as a normal contact")

    damage.on_anomaly_before_activate(ghost, fighter, {})
    t.ok(state[11] and state[11].flee, "a fighter runs from a ghost too")
    t.eq(state[11].took_damage, nil, "and not as a normal contact")
    state[11].flee, state[11].flee_blocked = nil, w.G.time_global() + 1000
    damage.on_anomaly_before_activate(sphere, fighter, {})
    t.eq(state[11].took_damage, true, "with nowhere to run, a moving anomaly NDA manages is a normal contact")
end

local function near(a, b) return math.abs(a - b) < 1e-9 end

local function armored()
    local w = H.new({ settings = { debug_mode = true } })
    w:mod("core").update_mcm_cache()
    w.outfits.stalker_suit = { "suit", "helm" }
    w.outfits.stalker_hood = { "helm", "helm2" }
    w.outfits.stalker_gone = { "removed_suit" }
    w.sections.removed_suit = false
    w.params["helm|kind"], w.params["helm2|kind"] = "o_helmet", "o_helmet"
    local function npc(id, visual)
        local n = w:npc({ id = id, name = visual })
        n._visual = "actors\\stalker_neutral\\" .. visual
        return n
    end
    return w, w:mod("damage"), npc, w.G.hit
end

do
    local w, damage, npc, hit = armored()
    w.params["suit|shock_protection"], w.params["helm|shock_protection"] = 2.0, 0.5
    w.params["suit|strike_protection"] = 0.3
    w.params["actor_immunities_gd_stalker|shock_immunity"] = 1.2
    w.params["actor_immunities_gd_master|shock_immunity"] = 2
    local suit = npc(10, "stalker_suit")

    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 0.75), 0.6), "base game: a tenth of the shock protection comes off, then the difficulty applies")
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.strike, 0.5), 0.2), "impact protection comes off in full")
    t.eq(damage.get_npc_anomaly_damage(suit, hit.strike, 0.2), 0, "a hit weaker than the armor does nothing, as for the player")
    t.eq(damage.get_npc_anomaly_damage(suit, hit.radiation, 0.4), 0.4, "radiation is left alone")
    suit._rank = "legend"
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 0.75), 0.48), "the rank bonus takes its share after the armor")
    suit._rank = "novice"
    w.difficulty = 3
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 0.75), 1.0), "a higher difficulty hurts stalkers more too")
    t.eq(w:count("%[ARMOR%].*%(novice%) in %[suit %+ helm%] took a shock hit of 0.75"), 2, "the log names what it wears")
end

do
    local w, damage, npc, hit = armored()
    local percent = { ["suit|1"] = 20, ["helm|1"] = 10, ["suit|5"] = 60, ["helm|5"] = 20, ["suit|11"] = 12 }
    local calls = 0
    w.G.grok_actor_damage_balancer = {
        game_num = 2,
        get_outfit_value = function(obj, section, hit_type)
            assert(obj == nil)
            calls = calls + 1
            return percent[section .. "|" .. hit_type] or 0
        end,
    }
    local suit, bare, hood, gone = npc(10, "stalker_suit"), npc(11, "stalker_bare"), npc(12, "stalker_hood"), npc(13, "stalker_gone")

    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 1), 0.7 * 0.8), "GAMMA: outfit and helmet percentages add up, then the difficulty applies")
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.strike, 1), 0.35 * 0.8), "protection stops at the player's 65 percent")
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.light_burn, 1), 0.88 * 0.8), "light burns count as burns")
    t.ok(near(damage.get_npc_anomaly_damage(bare, hit.shock, 1), 0.8), "no outfit, no protection")
    t.ok(near(damage.get_npc_anomaly_damage(hood, hit.shock, 1), 0.9 * 0.8), "only the first of two helmets counts")
    t.ok(near(damage.get_npc_anomaly_damage(gone, hit.shock, 1), 0.8), "an outfit missing from the configs is skipped")
    local before = calls
    damage.get_npc_anomaly_damage(suit, hit.shock, 1)
    t.eq(calls, before, "protection is looked up once per item and damage type")

    suit._worn = { [7] = {} }
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 1), 0.8), "armor really worn is left to the engine")
    suit._worn = { [12] = {} }
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 1), 0.8), "a real helmet too")
    suit._worn = nil

    local legend = npc(14, "stalker_suit")
    for rank, taken in pairs({ novice = 0.7, trainee = 0.7, experienced = 0.67, professional = 0.64,
                               veteran = 0.6, expert = 0.56, master = 0.53, legend = 0.5, odd_rank = 0.7 }) do
        legend._rank = rank
        t.ok(near(damage.get_npc_anomaly_damage(legend, hit.shock, 1), taken * 0.8), rank .. " has the right bonus")
    end
    legend._rank = "legend"
    t.ok(near(damage.get_npc_anomaly_damage(legend, hit.strike, 1), 0.35 * 0.8), "the bonus does not lift the 65 percent limit")
    t.eq(damage.get_npc_anomaly_damage(legend, hit.radiation, 1), 1, "or touch radiation")
    legend._worn = { [7] = {} }
    t.ok(near(damage.get_npc_anomaly_damage(legend, hit.shock, 1), 0.8 * 0.8), "it counts with armor really worn")

    w.G.grok_actor_damage_balancer.game_num = nil
    t.ok(near(damage.get_npc_anomaly_damage(bare, hit.shock, 1), 1), "an unknown difficulty changes nothing")
    w.G.grok_actor_damage_balancer.game_num = 2

    w.G.death_manager = nil
    damage.reset_protection_cache()
    t.ok(near(damage.get_npc_anomaly_damage(suit, hit.shock, 1), 0.8), "nothing breaks without the game's outfit table")
end

do
    local w, damage, npc, hit = armored()
    w.params["suit|strike_protection"] = 0.25
    local suit = npc(10, "stalker_suit")
    local zone = w:anomaly({ id = 1, name = "z", section = "zone_something_new" })
    local shit = { draftsman = zone, power = 1, type = hit.strike }
    damage.on_npc_before_hit(suit, shit, 0, {})
    t.eq(shit.power, 0.75, "an anomaly hit is reduced by its damage type, whatever the anomaly is called")

    shit = { draftsman = w:npc({ id = 20 }), power = 1, type = hit.strike }
    shit.draftsman.is_anomaly = function() return false end
    damage.on_npc_before_hit(suit, shit, 0, {})
    t.eq(shit.power, 1, "a hit from a stalker is left alone")

    w.settings.enable_armor_damage_mult = false
    w:mod("core").update_mcm_cache()
    shit = { draftsman = zone, power = 1, type = hit.strike }
    damage.on_npc_before_hit(suit, shit, 0, {})
    t.eq(shit.power, 1, "nothing changes when the option is off")
end

do
    local w, damage, npc, hit = armored()
    local zone = w:anomaly({ id = 1, name = "z", section = "zone_something_new" })
    local cry = w.G.stalker_ids.sound_injuring
    local function burn(who, power, kind, from)
        damage.on_npc_before_hit(who, { draftsman = from or zone, power = power, type = kind or hit.burn }, 0, {})
        return who._sounds and #who._sounds or 0
    end

    local victim = npc(10, "stalker_suit")
    t.eq(burn(victim, 1), 1, "a stalker hurt by an anomaly cries out")
    t.eq(victim._sounds[1], cry, "with the sound the game uses for gunshots")
    t.eq(burn(victim, 1), 1, "not on every hit")
    w:advance(3000)
    t.eq(burn(victim, 1), 2, "but again after a few seconds")

    t.eq(burn(npc(11, "stalker_suit"), 0.01), 0, "a hit too weak to feel is silent")
    t.eq(burn(npc(12, "stalker_suit"), 1, hit.radiation), 0, "so is radiation")
    local down = npc(13, "stalker_suit")
    down._wounded = true
    t.eq(burn(down, 1), 0, "the wounded keep their own sounds")
    local shooter = w:npc({ id = 20 })
    shooter.is_anomaly = function() return false end
    t.eq(burn(npc(14, "stalker_suit"), 1, hit.burn, shooter), 0, "the game handles hits from others")

    w.settings.enable_armor_damage_mult = false
    w:mod("core").update_mcm_cache()
    t.eq(burn(npc(15, "stalker_suit"), 1), 1, "Outfit Protection off changes nothing")

    local broken = npc(16, "stalker_suit")
    broken.play_sound = function() error("boom") end
    local shit = { draftsman = zone, power = 0.5, type = hit.burn }
    damage.on_npc_before_hit(broken, shit, 0, {})
    t.eq(shit.power, 0.5, "a sound that fails doesn't affect the hit")
end

t.done()
