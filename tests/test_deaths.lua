local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("deaths")
local vec = H.vec

local function info(w, extra)
    local i = { name = "zone_a", section = "zone_mine_electric_weak", time = w.now, state = "combat",
        rank = "veteran", community = "dolg", level = "l01_escape", pos = vec(1.4, 2.6, 3) }
    for k, v in pairs(extra or {}) do i[k] = v end
    return i
end

do
    local w = H.new()
    local deaths = w:mod("deaths")
    t.eq(deaths.get_faction_name("dolg"), "Duty", "known faction name")
    t.eq(deaths.get_faction_name("someone"), "someone", "unknown faction is passed through")
    t.eq(deaths.get_faction_name(nil), "Unknown", "no faction")
end

do
    local w = H.new({ settings = { debug_death_news = true } })
    w:actor()
    local deaths, state, kills = w:mod("deaths"), w:mod("state").npc_state, w:mod("kill_limit")
    w.settings.kill_cap_global = 1

    local dead = w:npc({ id = 10, name = "dead", alive = false })
    local alive = w:npc({ id = 11, name = "alive" })
    local stale = w:npc({ id = 12, name = "stale", alive = false })
    state[10] = { last_anomaly = info(w) }
    state[11] = { last_anomaly = info(w) }
    state[12] = { last_anomaly = info(w, { time = w.now - 6000 }) }
    state[13] = { last_anomaly = info(w) }

    deaths.check_anomaly_deaths(w.now)
    t.eq(w:count("%[NDA%]%[DEATH%] dead %(veteran Duty%) killed by zone_a %(zone_mine_electric_weak%) at l01_escape %[1, 3, 3%] while combat"),
        1, "a death shortly after a touch is reported")
    t.eq(w:count("give_game_news"), 1, "and sent as news when that option is on")
    t.eq(state[10].last_anomaly, nil, "the touch is consumed")
    t.eq(kills.kill_cap_reached("stalker", "novice", w.now), true, "the kill counts toward the rate limit")
    t.ok(state[11].last_anomaly ~= nil, "a survivor keeps its touch while it is recent")
    t.eq(state[12].last_anomaly, nil, "a touch older than the window is dropped")
    t.eq(w:count("%[DEATH%] stale"), 0, "and a late death is not blamed on the anomaly")
    t.eq(state[13].last_anomaly, nil, "an NPC that went offline is dropped")

    w:advance(6000)
    deaths.check_anomaly_deaths(w.now)
    t.eq(state[11].last_anomaly, nil, "the survivor's touch times out")
end

do
    local w = H.new()
    local deaths, state = w:mod("deaths"), w:mod("state").npc_state
    w:npc({ id = 10, name = "dead", alive = false })
    state[10] = { last_anomaly = info(w) }
    deaths.check_anomaly_deaths(w.now)
    t.eq(w:count("%[DEATH%]"), 0, "nothing is printed with debug and death news both off")
    t.eq(state[10].last_anomaly, nil, "but the death is still processed")
end

t.done()
