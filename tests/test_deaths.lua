local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("deaths")
local vec = H.vec

local DEATH = "from_death_callback"

local function setup(settings)
    local s = { debug_death_news = true }
    for k, v in pairs(settings or {}) do s[k] = v end
    local w = H.new({ settings = s })
    w:mod("core").update_mcm_cache()
    w:actor()
    w.zone = w:anomaly({ id = 1, name = "zone_a", section = "zone_mine_electric_weak" })
    w.dead = w:npc({ id = 10, name = "dead", alive = false, rank = "veteran", community = "dolg", pos = vec(1.4, 2.6, 3) })
    w.shooter = w:npc({ id = 20, name = "shooter", community = "bandit" })
    w.capped = function() return (w:mod("kill_limit").kill_cap_reached("stalker", "novice", w.now)) end
    w.settings.kill_cap_global = 1
    return w, w:mod("deaths"), w:mod("state").npc_state
end

do
    local w = H.new()
    local deaths = w:mod("deaths")
    t.eq(deaths.get_faction_name("dolg"), "Duty", "known faction name")
    t.eq(deaths.get_faction_name("someone"), "someone", "unknown faction is passed through")
    t.eq(deaths.get_faction_name(nil), "Unknown", "no faction")
end

do
    local w, deaths, state = setup()
    state[10] = { last_anomaly = { name = "zone_a", section = "zone_mine_electric_weak", state = "combat",
        rank = "veteran", community = "dolg", level = "l01_escape", pos = vec(1.4, 2.6, 3) } }
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, DEATH)
    t.eq(w:count("%[NDA%]%[DEATH%] dead %(veteran Duty%) killed by zone_a %(zone_mine_electric_weak%) at l01_escape %[1, 3, 3%] while combat"),
        1, "a death the game blames on an anomaly is reported, with the last touch")
    t.eq(w:count("give_game_news"), 1, "and sent as news when that option is on")
    t.eq(w.capped(), true, "and counts toward the rate limit")
end

do
    local w, deaths, state = setup({ debug_mode = true, debug_death_map_spot = true })
    w:mod("damage").on_anomaly_before_activate(w.zone, w:npc({ id = 11, name = "shot", enemy = {} }), {})
    t.ok(state[11].last_anomaly ~= nil, "the victim had just touched an anomaly")
    w.objects[11]._alive = false
    deaths.on_npc_hit(w.objects[11], 1, vec(), w.shooter, DEATH)
    t.eq(w:count("killed by"), 0, "being shot next to an anomaly is not an anomaly death")
    t.eq(w:count("give_game_news"), 0, "sends no news")
    t.eq(w:count("map_add_object_spot"), 0, "adds no marker")
    t.eq(w.capped(), false, "and does not count toward the rate limit")
    t.eq(w:count("%[DEATH%] %[shot%] killer=%[shooter%] anomaly=false"), 1, "the debug log names the real killer")
end

do
    local w, deaths, state = setup()
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, DEATH)
    t.eq(w:count("dead %(veteran Duty%) killed by zone_a"), 1, "a death with no recorded touch is described from the corpse")

    w, deaths, state = setup()
    state[10] = { last_anomaly = { name = "zone_b", section = "zone_b", rank = "novice", community = "bandit" } }
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, DEATH)
    t.eq(w:count("dead %(veteran Duty%) killed by zone_a"), 1, "a touch of another anomaly is not used")
end

do
    local w, deaths = setup()
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, 15)
    t.eq(w.capped(), false, "an ordinary hit is not a death")
    deaths.on_npc_hit(w.dead, 1, vec(), nil, DEATH)
    t.eq(w.capped(), false, "a death with no killer is ignored")
    w.surge = true
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, DEATH)
    t.eq(w.capped(), false, "nothing is counted while paused for an emission")
    w.surge = false
    w.settings.mod_enabled = false
    w:mod("core").update_mcm_cache()
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, DEATH)
    t.eq(w.capped(), false, "or while the mod is off")
    t.eq(w:count("PCALL_FAIL"), 0, "without errors")
end

do
    local w, deaths = setup({ debug_death_news = false })
    deaths.on_npc_hit(w.dead, 1, vec(), w.zone, DEATH)
    t.eq(w:count("%[DEATH%]"), 0, "nothing is printed with debug and death news both off")
    t.eq(w.capped(), true, "but the death still counts")
end

t.done()

