local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("flee")
local vec = H.vec

local function setup()
    local w = H.new({ settings = { debug_mode = true } })
    w:mod("core").update_mcm_cache()
    w.G.xr_logic = {}
    w.G.xr_evaluators_id = { sidor_wounded_base = 501, wounded_exist = 502 }
    w.G.xr_actions_id = { state_mgr = 192, alife = H.ids.action_alife_planner }
    w.G.xr_danger = { actid = 601 }
    local ghost = w:anomaly({ id = 1, name = "ghost1", section = "zone_mine_ghost", pos = vec(0, 0, 0) })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(2, 0, 0) })
    w.vertices[1] = vec(2, 0, 0)
    return w, w:mod("flee"), npc, ghost, w:mod("state").npc_state
end

do
    local w, flee, npc, ghost, state = setup()
    t.eq(flee.flee_zone(npc), nil, "nobody runs without a reason")
    t.eq(flee.start_flee(npc, ghost), true, "a hit starts the run")
    t.eq(flee.flee_zone(npc), ghost, "from the zone that hit")
    npc._pos = vec(12.5, 0, 0)
    t.eq(flee.flee_zone(npc), nil, "until it is far enough away")
    t.eq(w:count("stopped running from %[ghost1%].*clear"), 1, "and the log says so")

    npc._pos = vec(2, 0, 0)
    flee.start_flee(npc, ghost)
    ghost._pos = vec(-11, 0, 0)
    t.eq(flee.flee_zone(npc), nil, "the distance is to where the zone is now")
end

do
    local w, flee, npc, ghost, state = setup()
    flee.start_flee(npc, ghost)
    w:advance(6000)
    flee.start_flee(npc, ghost)
    w:advance(6000)
    t.eq(flee.flee_zone(npc), ghost, "another hit extends the run")
    t.eq(state[10].flee_count, 1, "as the same run")
    flee.start_flee(npc, ghost)
    w:advance(3100)
    t.eq(flee.flee_zone(npc), nil, "but not forever")

    flee.start_flee(npc, ghost)
    flee.stop_flee(npc, "test")
    flee.start_flee(npc, ghost)
    flee.stop_flee(npc, "test")
    t.eq(flee.start_flee(npc, ghost), false, "a fourth run within a minute is refused")
    w:advance(60000)
    t.eq(flee.start_flee(npc, ghost), true, "and allowed again later")
end

do
    local w, flee, npc, ghost = setup()
    npc._wounded = true
    t.eq(flee.start_flee(npc, ghost), false, "the wounded do not run")
    npc._wounded = false
    npc._enemy = {}
    t.eq(flee.start_flee(npc, ghost), false, "nor do those in a fight")
    npc._enemy = nil
    flee.start_flee(npc, ghost)
    npc._enemy = {}
    t.eq(flee.flee_zone(npc), nil, "a fight ends the run")
    npc._enemy = nil
    flee.start_flee(npc, ghost)
    w.objects[1] = nil
    t.eq(flee.flee_zone(npc), nil, "so does the anomaly going away")
end

do
    local w, flee, npc, ghost = setup()
    local vid, p = flee.pick_flee_vertex(npc, ghost)
    t.ok(vid and p.x == 16 and p.z == 0, "runs straight away from the zone")

    w:anomaly({ id = 2, name = "zone_blocking", pos = vec(12, 0, 0), radius = 6 })
    w:mod("cache").invalidate_cache()
    vid, p = flee.pick_flee_vertex(npc, ghost)
    t.ok(vid and math.abs(p.z) > 1, "turns aside when another anomaly is in the way")

    npc._pos = vec(0, 0, 0)
    w.vertices[1] = vec(0, 0, 0)
    t.ok(flee.pick_flee_vertex(npc, ghost), "finds a way out from the very centre")

    npc._accessible = false
    t.eq(flee.pick_flee_vertex(npc, ghost), nil, "returns nothing when no vertex is reachable")
end

do
    local w, flee, npc, ghost, state = setup()
    local function planned() return { pre = {}, add_precondition = function(self, p) self.pre[p.id] = p.value end } end
    local others = { [H.ids.action_anomaly_planner] = planned(), [H.ids.action_alife_planner] = planned(), [194] = planned() }
    local evaluators, actions = {}, {}
    npc.motivation_action_manager = function()
        return {
            add_evaluator = function(_, id, e) evaluators[id] = e end,
            add_action = function(_, id, a) actions[id] = a end,
            action = function(_, id) return others[id] end,
        }
    end

    flee.on_game_start()
    t.eq(w.G.schemes.nda_flee, "zz_nda_flee", "the behaviour is registered")

    local temp = {}
    flee.add_to_binder(npc, nil, "nda_flee", "sec", {}, temp)
    flee.configure_actions(npc, nil, "nda_flee", "sec", 0, temp)
    local eva, act = evaluators[flee.evaid], actions[flee.actid]
    t.ok(eva and act, "every stalker gets the evaluator and the action")
    for id, other in pairs(others) do
        t.eq(other.pre[flee.evaid], false, "action " .. id .. " waits for the run")
    end
    t.eq(act.pre[501], false, "a wounded NPC cannot run")

    eva.object, act.object = npc, npc
    t.eq(eva:evaluate(), false, "idle without a hit")
    flee.start_flee(npc, ghost)
    t.eq(eva:evaluate(), true, "active after one")
    act:initialize()
    act:execute()
    t.eq(npc._state, "panic", "the NPC runs")
    t.eq(w.vertices[npc._dest].x, 16, "to the chosen spot")
    act:finalize()
    t.eq(npc._move, H.move.walk, "and walks afterwards")

    npc._accessible = false
    act:initialize()
    act:execute()
    t.eq(state[10].flee, nil, "gives up with nowhere to run")

    npc._alive = false
    temp = {}
    flee.add_to_binder(npc, nil, "nda_flee", "sec", {}, temp)
    t.eq(evaluators[flee.evaid].const, false, "a corpse only gets a constant")
    t.eq(temp.needs_configured, false, "and nothing to configure")
end

t.done()
