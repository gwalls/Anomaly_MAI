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
    local w = H.new()
    local damage = w:mod("damage")
    local zone = w:anomaly({ id = 1, name = "z", section = "zone_mine_electric_weak" })
    local odd = w:anomaly({ id = 2, name = "o", section = "zone_something_else" })
    local npc = w:npc({ id = 10 })
    npc._outfit = { section = function() return "exo" end }
    w.params["exo|shock_protection"] = 0.25

    t.eq(damage.get_anomaly_protection_type("zone_mine_electric_weak"), "shock_protection", "electric maps to shock")
    t.eq(damage.get_anomaly_protection_type("zone_mine_gravitational_weak"), "strike_protection", "gravity maps to strike")
    t.eq(damage.get_anomaly_protection_type("zone_something_else"), nil, "unknown sections map to nothing")
    t.eq(damage.get_npc_outfit_protection(npc, "shock_protection"), 0.25, "protection is read from the outfit")
    t.eq(damage.get_npc_dmg_mult(npc, zone), 0.75, "damage is scaled by protection")
    t.eq(damage.get_npc_dmg_mult(npc, odd), 1.0, "no scaling for an unknown anomaly type")
    t.eq(damage.get_npc_dmg_mult(npc, nil), 1.0, "no scaling with no anomaly")

    local shit = { draftsman = zone, power = 1.0 }
    damage.on_npc_before_hit(npc, shit, 0, {})
    t.eq(shit.power, 0.75, "an anomaly hit is scaled")
    shit = { draftsman = w:npc({ id = 20 }), power = 1.0 }
    shit.draftsman.is_anomaly = function() return false end
    damage.on_npc_before_hit(npc, shit, 0, {})
    t.eq(shit.power, 1.0, "a hit from a stalker is left alone")

    w.settings.enable_armor_damage_mult = false
    shit = { draftsman = zone, power = 1.0 }
    damage.on_npc_before_hit(npc, shit, 0, {})
    t.eq(shit.power, 1.0, "no scaling when the option is off")
    w.settings.enable_armor_damage_mult = true

    w.params["exo|shock_protection"] = 0.5
    damage.reset_protection_cache()
    t.eq(damage.get_npc_dmg_mult(npc, zone), 0.5, "protection is read live")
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
    t.eq(state[11], nil, "nobody runs from a ghost in the middle of a fight")
    damage.on_anomaly_before_activate(sphere, fighter, {})
    t.eq(state[11].took_damage, true, "a moving anomaly NDA manages is then a normal contact")
end

t.done()
