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
    w.G.xr_actions_id = { state_mgr = 192, alife = H.ids.action_alife_planner, corpse_exist = 142, wounded_exist = 147 }
    w.G.xr_danger = { actid = 601 }
    local ghost = w:anomaly({ id = 1, name = "ghost1", section = "zone_mine_ghost", pos = vec(0, 0, 0) })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(2, 0, 0) })
    w.vertices[1] = vec(2, 0, 0)
    return w, w:mod("flee"), npc, ghost, w:mod("state").npc_state
end

local function give_job(w, npc)
    local info = { begin_job = true }
    w.server[npc:id()] = { m_smart_terrain_id = 900 }
    w.server[900] = { npc_info = { [npc:id()] = info } }
    return info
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
    flee.start_flee(npc, ghost)
    w.objects[1] = nil
    t.eq(flee.flee_zone(npc), nil, "the anomaly going away ends the run")
end

do
    local w, flee, npc, ghost, state = setup()
    w.params["zone_mine_ghost|class"] = "ZS_MBALD"
    give_job(w, npc)
    w:actor(vec(20, 0, 0))
    npc._enemy = {}
    for _ = 1, 5 do
        npc._pos = vec(2, 0, 0)
        t.eq(flee.start_flee(npc, ghost), true, "a stalker in a fight runs as often as it is hit")
        t.eq(flee.flee_zone(npc), ghost, "the fight doesn't stop it")
        npc._pos = vec(12.5, 0, 0)
        t.eq(flee.flee_zone(npc), nil, "it stops once clear")
        t.eq(flee.wait_zone(npc), nil, "and returns to the fight instead of waiting")
    end
    t.eq(w:count("running from %[ghost1%] %(in a fight%)"), 5, "which is logged")
    t.eq(state[10].flee_count, nil, "without using up runs")

    npc._pos = vec(2, 0, 0)
    flee.start_flee(npc, ghost)
    flee.no_way_out(npc, "test")
    t.eq(flee.start_flee(npc, ghost), false, "with nowhere to run it fights on")
    w:advance(1500)
    t.eq(flee.start_flee(npc, ghost), true, "and tries again a little later")
    flee.stop_flee(npc, "test")

    w.G.db.actor._pos = vec(200, 0, 0)
    t.eq(flee.start_flee(npc, ghost), false, "a harmless touch doesn't interrupt a fight")
    w.G.db.actor._pos = vec(20, 0, 0)
    npc._community = "zombied"
    t.eq(flee.start_flee(npc, ghost), false, "the zombified don't care")
end

do
    local w, flee, npc, ghost = setup()
    w.params["zone_mine_ghost|class"] = "ZS_MBALD"
    give_job(w, npc)
    w:actor(vec(20, 0, 0))
    flee.start_flee(npc, ghost)
    npc._enemy = {}
    t.eq(flee.flee_zone(npc), ghost, "a camper that is attacked while running gets clear first")
    npc._pos = vec(12.5, 0, 0)
    t.ok(flee.flee_zone(npc) == nil and flee.wait_zone(npc) == nil, "then fights")
    npc._enemy = nil
    npc._pos = vec(2, 0, 0)
    flee.start_flee(npc, ghost)
    npc._pos = vec(12.5, 0, 0)
    t.eq(flee.wait_zone(npc), ghost, "after the fight it keeps away as before")
    npc._enemy = {}
    t.eq(flee.start_flee(npc, ghost), true, "being hit in a new fight while waiting")
    t.eq(w:count("%(in a fight%)"), 1, "starts a run of its own")
end

do
    local w, flee, npc, ghost, state = setup()
    local flame = w:anomaly({ id = 5, name = "flame", section = "zone_mine_thermal", pos = vec(100, 0, 0) })
    w:mod("cache").invalidate_cache()
    local contact = { id = 5, name = "flame" }
    npc._pos = vec(102, 0, 0)
    w.vertices[1] = vec(102, 0, 0)
    state[10] = { feel_on = true }

    t.eq(flee.get_clear(npc, contact), false, "a stalker without a route sprints as before")
    w.G.db.storage[10] = { active_scheme = "walker" }
    npc._wounded = true
    t.eq(flee.get_clear(npc, contact), false, "the wounded don't run")
    npc._wounded, npc._enemy = false, {}
    t.eq(flee.get_clear(npc, contact), false, "nor does anyone in a fight")
    npc._enemy, npc._community = nil, "zombied"
    t.eq(flee.get_clear(npc, contact), false, "nor the zombified")
    npc._community = "stalker"
    t.eq(flee.get_clear(npc, { id = 5, name = "other" }), false, "an id that now names something else is ignored")
    t.eq(flee.get_clear(npc, { id = 1, name = "ghost1", moving = true }), false, "moving anomalies have their own rules")

    t.eq(flee.get_clear(npc, contact), true, "a patroller stuck in a still anomaly runs clear of it")
    t.eq(flee.flee_zone(npc), flame, "from the zone")
    t.eq(flee.wait_zone(npc), nil, "without waiting")
    npc._pos = vec(105.5, 0, 0)
    t.eq(flee.flee_zone(npc), flame, "a step outside isn't enough")
    npc._pos = vec(106.5, 0, 0)
    npc._accessible = false
    t.eq(flee.flee_zone(npc), flame, "nor is a spot the path finder still counts as blocked")
    npc._accessible = nil
    t.eq(flee.flee_zone(npc), nil, "3 m clear on open ground is")
    t.eq(w:count("stopped getting clear of %[flame%].*out of it"), 1, "and the log says so")
    t.eq(w:count("running from"), 0, "without looking like a run from a moving anomaly")
    t.eq(state[10].flee_count, nil, "or using one up")

    npc._pos = vec(102, 0, 0)
    flee.get_clear(npc, contact)
    w:advance(8100)
    t.eq(flee.flee_zone(npc), nil, "it doesn't go on forever")

    flee.get_clear(npc, contact)
    ghost._pos = vec(107, 0, 0)
    t.eq(flee.flee_zone(npc), ghost, "a moving anomaly on the way takes over")
    t.ok(not state[10].flee.still, "as an ordinary run")
    t.eq(w:count("running from %[ghost1%] %(met on the way%)"), 1, "which is logged")
    flee.stop_flee(npc, "test")

    ghost._pos = vec(0, 0, 0)
    flee.get_clear(npc, contact)
    t.eq(flee.start_flee(npc, ghost), true, "so does being hit by one")
    t.ok(not state[10].flee.still and state[10].flee.zone_id == 1, "from then on")
    flee.stop_flee(npc, "test")

    flee.get_clear(npc, contact)
    flee.no_way_out(npc, "test")
    t.eq(state[10].flee, nil, "with nowhere to run it stops")
    t.eq(flee.get_clear(npc, contact), true, "and tries again while the engine can back it out")
    flee.no_way_out(npc, "test")
    state[10].feel_on = false
    t.eq(flee.get_clear(npc, contact), false, "without that it sprints")
    w:advance(10000)
    t.eq(flee.get_clear(npc, contact), true, "until some time has passed")
end

do
    local w, flee, npc, ghost = setup()
    local still = { { id = 7, name = "wall", section = "zone_mine_thermal", pos = vec(9, 0, 0) } }
    local vid, p = flee.pick_flee_vertex(npc, ghost, nil, still)
    t.ok(vid and math.abs(p.z) > 1, "a run from a still anomaly doesn't cross another one")
    vid, p = flee.pick_flee_vertex(npc, ghost)
    t.ok(vid and p.z == 0, "a run from a moving one still may")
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
    give_job(w, npc)
    for _ = 1, 6 do
        t.eq(flee.start_flee(npc, ghost), true, "a stalker at its camp may always run")
        state[10].flee = nil
    end
    flee.start_flee(npc, ghost)
    t.eq(flee.wait_zone(npc), nil, "it runs first")
    npc._pos = vec(12.5, 0, 0)
    t.eq(flee.flee_zone(npc), nil, "stops once clear")
    t.eq(flee.wait_zone(npc), ghost, "and waits instead of going back")
    t.eq(w:count("%(clear%), keeping away from its camp"), 1, "which is logged")
    w:advance(300000)
    t.eq(flee.wait_zone(npc), ghost, "for as long as the anomaly circles the camp")

    ghost._pos = vec(6, 0, 0)
    t.eq(flee.flee_zone(npc), ghost, "runs again when it comes close")
    t.eq(flee.wait_zone(npc), nil, "instead of waiting")
    t.eq(w:count("running from %[ghost1%] %(at its camp%)"), 8, "and every run is logged")
    npc._pos = vec(20, 0, 0)
    t.eq(flee.wait_zone(npc), ghost, "and waits again further out")

    ghost._pos = vec(-30, 0, 0)
    t.eq(flee.wait_zone(npc), nil, "returns once the anomaly has left the camp")
    t.eq(w:count("going back after 300s away from %[ghost1%] %(anomaly moved off%)"), 1, "which is logged too")
end

do
    local function waiting()
        local w, flee, npc, ghost, state = setup()
        local info = give_job(w, npc)
        flee.start_flee(npc, ghost)
        npc._pos = vec(12.5, 0, 0)
        assert(flee.wait_zone(npc))
        return w, flee, npc, ghost, info
    end
    local w, flee, npc = waiting()
    npc._enemy = {}
    t.eq(flee.wait_zone(npc), nil, "a fight ends the wait")
    w, flee, npc = waiting()
    npc._wounded = true
    t.eq(flee.wait_zone(npc), nil, "so does being wounded")
    w, flee, npc = waiting()
    w.surge = true
    t.eq(flee.wait_zone(npc), nil, "and an emission, so it can take shelter")
    w, flee, npc = waiting()
    w.objects[1] = nil
    t.eq(flee.wait_zone(npc), nil, "and the anomaly disappearing")
    local ghost, info
    w, flee, npc, ghost, info = waiting()
    info.begin_job = false
    w:advance(2000)
    t.eq(flee.wait_zone(npc), nil, "and being sent somewhere else")
end

do
    local w, flee, npc, ghost = setup()
    t.eq(flee.works_here(npc), false, "a stalker without a camp is passing through")
    local info = give_job(w, npc)
    t.eq(flee.works_here(npc), true, "one doing a job there isn't")
    w.G.db.storage[10] = { active_scheme = "walker" }
    t.eq(flee.works_here(npc), false, "one walking a route is")
    w.G.db.storage[10] = nil
    info.begin_job = false
    t.eq(flee.works_here(npc), false, "and so is one still on the way")
end

do
    local w, flee, npc, ghost, state = setup()
    w.params["zone_mine_ghost|class"] = "ZS_MBALD"
    w:actor(vec(200, 0, 0))
    t.eq(flee.start_flee(npc, ghost), false, "a touch that can't hurt doesn't turn a traveller around")
    t.eq((state[10] or {}).flee_count, nil, "or use up a run")
    w.G.db.actor._pos = vec(90, 0, 0)
    t.eq(flee.start_flee(npc, ghost), true, "it does once the player is close enough for it to hurt")
    state[10].flee = nil
    w.G.db.actor._pos = vec(200, 0, 0)
    w.params["zone_mine_ghost|use_secondary_hit"] = true
    t.eq(flee.start_flee(npc, ghost), true, "a lasting burn hurts at any distance")
    state[10].flee = nil
    w.params["zone_mine_ghost|use_secondary_hit"] = nil
    w.params["zone_mine_ghost|class"] = "ZS_GALAN"
    t.eq(flee.start_flee(npc, ghost), true, "and so does gravity")
    state[10].flee = nil
    w.params["zone_mine_ghost|class"] = "ZS_MBALD"
    give_job(w, npc)
    t.eq(flee.start_flee(npc, ghost), true, "a stalker at its camp gets out of the way regardless")
end

do
    local w, flee, npc, ghost = setup()
    local ray = w.G.level.vertex_in_direction
    w.G.level.vertex_in_direction = function(vid, dir, dist)
        local from = w.vertices[vid]
        if vid == 1 then dist = math.min(dist, 5 / math.max(math.abs(dir.x), 0.01), 3 / math.max(math.abs(dir.z), 0.01)) end
        return ray(vid, dir, dist)
    end
    local vid, p = flee.pick_flee_vertex(npc, ghost)
    t.ok(vid and p:distance_to(ghost:position()) >= 12, "goes around a corner when straight lines are too short")

    w.G.level.vertex_in_direction = function(vid) return vid end
    local none, why = flee.pick_flee_vertex(npc, ghost)
    t.ok(none == nil and why:find("21 blocked"), "says why there is nowhere to run")
end

do
    local w, flee, npc, ghost = setup()
    npc._pos, w.vertices[1] = vec(0.5, 0, 4), vec(0.5, 0, 4)
    local vid, p = flee.pick_flee_vertex(npc, ghost, vec(0, 0, 14))
    t.ok(vid and p:distance_to(vec(0, 0, 14)) >= 12, "keeps away from the place it was hit as well")
end

do
    local w, flee, npc, ghost, state = setup()
    local function planned() return { pre = {}, add_precondition = function(self, p) self.pre[p.id] = p.value end } end
    local others = { [H.ids.action_anomaly_planner] = planned(), [H.ids.action_alife_planner] = planned(), [194] = planned(),
        [H.ids.action_danger_planner] = planned(), [142] = planned(), [147] = planned(),
        [H.ids.action_combat_planner] = planned(), [700] = planned(), [720] = planned() }
    w.G.axr_fight_from_cover, w.G.rx_ff = { actid = 700 }, { actid = 710 }
    local evaluators, actions = {}, {}
    npc.motivation_action_manager = function()
        return {
            add_evaluator = function(_, id, e) evaluators[id] = e end,
            add_action = function(_, id, a) actions[id] = a end,
            action = function(_, id)
                local best
                for other in pairs(others) do
                    if other >= id and (not best or other < best) then best = other end
                end
                return others[best]
            end,
        }
    end

    flee.on_game_start()
    t.eq(w.G.schemes.nda_flee, "zz_nda_flee", "the behaviour is registered")

    local temp = {}
    flee.add_to_binder(npc, nil, "nda_flee", "sec", {}, temp)
    flee.configure_actions(npc, nil, "nda_flee", "sec", 0, temp)
    local eva, act = evaluators[flee.evaid], actions[flee.actid]
    t.ok(eva and act, "every stalker gets the evaluator and the action")
    for _, id in ipairs({ H.ids.action_anomaly_planner, H.ids.action_alife_planner, 194, H.ids.action_danger_planner,
        H.ids.action_combat_planner, 700, 142, 147 }) do
        local other = others[id]
        t.eq(other.pre[flee.evaid], false, "action " .. id .. " waits for the run")
    end
    t.eq(others[720].pre[flee.evaid], nil, "an action the NPC doesn't have isn't mistaken for the next one")
    t.eq(others[H.ids.action_combat_planner].pre[flee.wait_evaid], nil, "fighting doesn't wait")
    t.eq(others[H.ids.action_alife_planner].pre[flee.wait_evaid], false, "normal life waits for the anomaly to leave")
    t.eq(others[142].pre[flee.wait_evaid], false, "so does looting")
    t.eq(others[147].pre[flee.wait_evaid], false, "and helping the wounded")
    t.eq(others[H.ids.action_danger_planner].pre[flee.wait_evaid], nil, "but not reacting to danger")
    local scripted = planned()
    flee.npc_add_precondition(scripted)
    t.ok(scripted.pre[flee.evaid] == false and scripted.pre[flee.wait_evaid] == false, "camp jobs wait for both")
    t.eq(act.pre[501], false, "a wounded NPC cannot run")
    t.ok(act.pre[502] == nil and others[147].pre[flee.evaid] == false, "someone to help doesn't stop the run, the help waits for it")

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

    w:anomaly({ id = 5, name = "flame", section = "zone_mine_thermal", pos = vec(-1, 0, 0) })
    w:mod("cache").invalidate_cache()
    ghost._pos = vec(-300, 0, 0)
    w.G.db.storage[10] = { active_scheme = "walker" }
    npc._accessible, npc._state = nil, nil
    w:clear_log()
    flee.get_clear(npc, { id = 5, name = "flame" })
    act:initialize()
    act:execute()
    t.eq(npc._state, "panic", "a patroller in a still anomaly runs the same way")
    t.ok(w.vertices[npc._dest].x > 10, "away from it")
    act:finalize()
    npc._accessible = false
    act:initialize()
    act:execute()
    t.eq(w:count("stopped getting clear of %[flame%].*no spot found"), 1, "and gives up when boxed in")
    t.eq(w:count("way past"), 0, "without trying to slip past")
    w.G.db.storage[10] = nil
    ghost._pos = vec(0, 0, 0)

    give_job(w, npc)
    state[10].flee_count = 0
    local wait_eva, wait_act = evaluators[flee.wait_evaid], actions[flee.wait_actid]
    wait_eva.object, wait_act.object = npc, npc
    t.eq(wait_act.pre[H.ids.property_danger], false, "danger interrupts the wait")
    t.eq(wait_eva:evaluate(), false, "no wait without a run")
    flee.start_flee(npc, ghost)
    act:initialize()
    act:execute()
    t.eq(wait_eva:evaluate(), true, "at a camp with nowhere to run it stays put")
    t.eq(eva:evaluate(), false, "without running")
    t.eq(w:count("found no spot away from %[ghost1%]: .*restricted.*no way past") > 0, true, "and the log says why")
    wait_act:initialize()
    wait_act:execute()
    t.eq(npc._state, "guard", "it stands and watches")
    t.eq(npc._dest, 1, "where it is")
    wait_act:finalize()
    w:advance(1500)
    npc._accessible = nil
    t.eq(eva:evaluate(), true, "and soon tries again")

    npc._alive = false
    temp = {}
    flee.add_to_binder(npc, nil, "nda_flee", "sec", {}, temp)
    t.ok(evaluators[flee.evaid].const == false and evaluators[flee.wait_evaid].const == false, "a corpse only gets constants")
    t.eq(temp.needs_configured, false, "and nothing to configure")
end

local function tunnel(w, from, to)
    w.G.level.vertex_in_direction = function(vid, dir, dist)
        if math.abs(dir.z) > 0.01 then return vid end
        local start = w.vertices[vid]
        local x = math.max(from, math.min(to, start.x + dir.x * dist))
        if math.abs(x - start.x) < 1 then return vid end
        w.vertices[#w.vertices + 1] = vec(x, start.y, start.z)
        return #w.vertices
    end
end

local function runner(w, flee, npc)
    local actions = {}
    npc.motivation_action_manager = function()
        return { add_evaluator = function() end, add_action = function(_, id, a) actions[id] = a end, action = function() end }
    end
    flee.add_to_binder(npc, nil, "nda_flee", "sec", {}, {})
    local act = actions[flee.actid]
    act.object = npc
    return act
end

do
    local w, flee, npc, ghost, state = setup()
    give_job(w, npc)
    local second = w:anomaly({ id = 2, name = "ghost2", section = "zone_mine_ghost", pos = vec(16, 0, 0), radius = 1 })
    t.eq(#w:mod("cache").get_moving_zones(), 2, "moving anomalies are listed although they are on the ignore list")
    local vid, p = flee.pick_flee_vertex(npc, ghost)
    t.ok(vid and p:distance_to(second:position()) >= 5, "doesn't run into a second moving anomaly")

    tunnel(w, 0, 40)
    vid, p = flee.pick_flee_vertex(npc, ghost)
    t.ok(vid and p.x < 16, "in a tunnel it stops between the two")
    second._pos = vec(9, 0, 0)
    t.eq(flee.pick_flee_vertex(npc, ghost), nil, "and doesn't run through the second one to get away")

    second._pos = vec(18, 0, 0)
    flee.start_flee(npc, ghost)
    npc._pos = vec(12.5, 0, 0)
    t.eq(flee.flee_zone(npc), second, "clear of one but next to another, it keeps running")
    npc._pos = vec(12.5, 0, 14)
    t.ok(flee.wait_zone(npc), "and waits once clear of both")
    second._pos = vec(12.5, 0, 9)
    t.eq(flee.flee_zone(npc), second, "a second anomaly coming close while waiting starts a run too")
    npc._pos = vec(12.5, 0, 30)
    t.ok(flee.wait_zone(npc), "after which it waits again")
    second._pos = vec(60, 0, 0)
    t.eq(flee.wait_zone(npc), ghost, "it doesn't go back while either one is at the camp")
    ghost._pos = vec(-60, 0, 0)
    t.eq(flee.wait_zone(npc), nil, "only when both have left")
end

do
    local w, flee, npc, ghost = setup()
    local passer = w:anomaly({ id = 2, name = "ghost2", section = "zone_mine_ghost", pos = vec(16, 0, 0), radius = 1 })
    w.params["zone_mine_ghost|class"] = "ZS_MBALD"
    w:actor(vec(20, 0, 0))
    flee.start_flee(npc, ghost)
    npc._pos = vec(12.5, 0, 0)
    t.eq(flee.flee_zone(npc), passer, "someone passing through runs on from a second one that can hurt it")
    flee.stop_flee(npc, "test")
    passer._enabled = false
    w:mod("cache").invalidate_cache()
    npc._pos = vec(2, 0, 0)
    flee.start_flee(npc, ghost)
    npc._pos = vec(12.5, 0, 0)
    t.eq(flee.flee_zone(npc), nil, "but not from one that is switched off")
end

local function boxed_in(rank, setup_more)
    local w, flee, npc, ghost, state = setup()
    give_job(w, npc)
    ghost._radius = 1
    ghost._pos = vec(5, 0, 4)
    npc._rank = rank
    tunnel(w, 0, 40)
    if setup_more then setup_more(w, npc, ghost) end
    flee.start_flee(npc, ghost)
    local act = runner(w, flee, npc)
    local rolls, real = {}, w.G.math.random
    w.G.math.random = function() rolls[#rolls + 1] = true; return w.roll or 100 end
    act:initialize()
    act:execute()
    w.G.math.random = real
    return w, flee, npc, ghost, state, act, #rolls
end

do
    local w, flee, npc, ghost, state, act, rolls = boxed_in("trainee", function(w) w.roll = 79 end)
    t.eq(rolls, 1, "a boxed in stalker rolls once to slip past")
    t.eq(npc._state, "panic", "and runs past when it passes")
    t.ok(w.vertices[npc._dest].x > 5, "to the far side of the anomaly")
    t.eq(w:count("slipping past %[ghost1%] %(roll 79 > 78%%%)"), 1, "at its running odds")

    npc._pos = vec(4, 0, 0)
    ghost._pos = vec(8, 0, 0.5)
    w:advance(300)
    act:execute()
    t.eq(w:count("turning back, an anomaly moved into the way"), 1, "it stops if the anomaly moves into the way")
end

do
    local w, flee, npc, ghost, state, act, rolls = boxed_in("trainee", function(w) w.roll = 78 end)
    t.ok(rolls == 1 and state[10].flee.waiting, "one that fails the roll stays where it is")
    t.eq(w:count("missed a way past %[ghost1%] %(roll 78 <= 78%%%)"), 1, "which is logged")
    w:advance(2000)
    t.eq(flee.slip_past(npc, ghost), nil, "it can't roll again right away")
    w:advance(3100)
    w.G.math.random = function() return 100 end
    t.ok(flee.slip_past(npc, ghost), "only after a few seconds")
end

do
    local _, _, _, _, _, _, rolls = boxed_in("trainee", function(w, npc, ghost) ghost._pos = vec(5, 0, 1) end)
    t.eq(rolls, 0, "no roll when the anomaly leaves no room")
    _, _, _, _, _, _, rolls = boxed_in("trainee", function(w)
        w:anomaly({ id = 3, name = "ghost2", section = "zone_mine_ghost", pos = vec(9, 0, 0), radius = 1 })
    end)
    t.eq(rolls, 0, "or when a second one is in the way")
    _, _, _, _, _, _, rolls = boxed_in("trainee", function(w)
        w:anomaly({ id = 3, name = "zone_still", pos = vec(9, 0, 0), radius = 1 })
    end)
    t.eq(rolls, 0, "or one that doesn't move")
end

do
    local w, flee, npc, ghost, state = setup()
    local act = runner(w, flee, npc)
    flee.start_flee(npc, ghost)
    npc.accessible = function() error("boom") end
    act:initialize()
    t.ok(pcall(act.execute, act), "an error while running never reaches the engine")
    t.eq(state[10].flee, nil, "it ends the run")
    t.eq(w:count("PCALL_FAIL.*boom"), 1, "and is logged")
end

local function approach(opts)
    opts = opts or {}
    local w, flee, npc, ghost, state = setup()
    w.params["zone_mine_ghost|class"] = "ZS_MBALD"
    w.settings.combat_only_damage = false
    w.settings.walking_immunity = false
    w.settings.safe_grace_period = 0
    w:mod("core").update_mcm_cache()
    w:actor(vec(20, 0, 0))
    w.G.math = setmetatable({ random = function()
        w.rolls = (w.rolls or 0) + 1
        return opts.roll or 100
    end }, { __index = math })
    npc._pos = vec(0, 0, 0)
    if opts.setup then opts.setup(w, npc, ghost, state) end
    local from, step = opts.from or vec(14, 0, 0), opts.step or vec(-1.2, 0, 0)
    for i = 0, opts.ticks or 7 do
        ghost._pos = vec(from.x + step.x * i, from.y + step.y * i, from.z + step.z * i)
        flee.watch_moving(npc)
        if state[10].flee and not opts.go_on then break end
        w:advance(250)
    end
    return w, flee, npc, ghost, state[10]
end

do
    local w, flee, npc, ghost, st = approach()
    t.eq(flee.flee_zone(npc), ghost, "a stalker runs from one that is heading for them")
    t.ok(npc._pos:distance_to(ghost._pos) > 6, "well before it gets there")
    t.eq(w:count("noticed %[ghost1%] coming %(roll 100 > 49%%%)"), 1, "if they notice it")
    t.eq(w:count("running from %[ghost1%] %(1 of 3, saw it coming%)"), 1, "which is logged")

    w, flee, npc, ghost, st = approach({ step = vec(0, 0, 0), from = vec(5, 0, 0) })
    t.eq(st.flee, nil, "nobody runs from one that stays where it is")
    w, flee, npc, ghost, st = approach({ step = vec(1.2, 0, 0), from = vec(2.5, 0, 0) })
    t.eq(st.flee, nil, "or is moving away")
    w, flee, npc, ghost, st = approach({ from = vec(14, 0, 8) })
    t.eq(st.flee, nil, "or will pass at a distance")
    w, flee, npc, ghost, st = approach({ from = vec(14, 6, 0), ticks = 14 })
    t.eq(st.flee, nil, "or passes a floor above")
    t.eq(w.rolls, nil, "and nobody rolls for those")
end

do
    local w, flee, npc, ghost, st = approach({ roll = 49 })
    t.eq(st.flee, nil, "one that fails the roll walks on")
    t.eq(w.rolls, 1, "and rolls once per approach")
    t.eq(w:count("didn't notice %[ghost1%] coming %(roll 49 <= 49%%%)"), 1, "which is logged")
    w, flee, npc, ghost, st = approach({ roll = 49, setup = function(world, _, zone)
        world.params["fireball_zone|class"] = "ZS_MBALD"
        zone._section = "fireball_zone"
    end })
    t.eq(w:count("noticed %[ghost1%] coming %(roll 49 > 34%%%)"), 1, "a fireball is easier to notice")
    w, flee, npc, ghost, st = approach({ roll = 49 })
    t.eq(flee.start_flee(npc, ghost), true, "it still runs when touched")
    t.eq(st.known_anomalies.ghost1.detected, true, "and knows about it from then on")

    w, flee, npc, ghost, st = approach({ roll = 1, setup = function(w, npc, _, state)
        local mate = w:npc({ id = 11, name = "mate", pos = vec(25, 0, 0) })
        w:squad("s", { npc, mate })
        state[11] = { known_anomalies = { ghost1 = { last_seen = w.now, detected = true } } }
    end })
    t.ok(st.flee and not w.rolls, "a squadmate who knows about it gives the warning")

    w, flee, npc, ghost, st = approach({ roll = 1, setup = function(w, npc, _, state)
        local mate = w:npc({ id = 11, name = "mate", pos = vec(40, 0, 0) })
        w:squad("s", { npc, mate })
        state[11] = { known_anomalies = { ghost1 = { last_seen = w.now, detected = true } } }
    end })
    t.ok(not st.flee and w.rolls == 1, "but not from 40 m away")

    w, flee, npc, ghost, st = approach({ setup = function(w)
        w.settings.anomaly_memory_decay = 0
        w:mod("core").update_mcm_cache()
    end, roll = 1 })
    t.eq(w.rolls, 1, "one roll per approach with the memory off too")
end

do
    local w, flee, npc, ghost, st = approach({ setup = function(_, npc) npc._wounded = true end })
    t.eq(st.flee, nil, "the wounded don't run from it")
    w, flee, npc, ghost, st = approach({ setup = function(_, npc) npc._community = "zombied" end })
    t.eq(st.flee, nil, "nor do the zombified")
    w, flee, npc, ghost, st = approach({ setup = function(w) w.G.db.actor._pos = vec(200, 0, 0) end })
    t.eq(st.flee, nil, "nor anyone it can't hurt")
    w, flee, npc, ghost, st = approach({ setup = function(w)
        w.settings.combat_only_damage = true
        w:mod("core").update_mcm_cache()
    end })
    t.eq(st.flee, nil, "nor anyone the settings protect")
    w, flee, npc, ghost, st = approach({ setup = function(w) w.surge = true end })
    t.eq(st.flee, nil, "nor during an emission, when the mod is paused")
    w, flee, npc, ghost, st = approach({ setup = function(w)
        w.settings.mod_enabled = false
        w:mod("core").update_mcm_cache()
    end })
    t.eq(st.flee, nil, "nor with the mod off")
end

do
    local w, flee, npc, ghost, st = approach({ setup = function(w, npc) give_job(w, npc) end })
    t.eq(w:count("%(at its camp, saw it coming%)"), 1, "a camper gets out of its way")
    w, flee, npc, ghost, st = approach({ setup = function(_, npc) npc._enemy, npc._rank = {}, "trainee" end })
    t.eq(w:count("%(in a fight, saw it coming%)"), 1, "so does someone in a fight")
    w = approach({ setup = function(_, npc) npc._enemy = {} end })
    t.eq(w:count("roll 100 <= 100%%"), 1, "but a novice in a fight never notices")

    w, flee, npc, ghost, st = approach()
    flee.no_way_out(npc, "test")
    for i = 1, 8 do
        ghost._pos = vec(8 - i, 0, 0)
        w:advance(250)
        flee.watch_moving(npc)
    end
    t.eq(w:count("saw it coming"), 1, "with nowhere to run it doesn't try again at once")
end

do
    local w, flee, npc, ghost, st = approach({ setup = function(w, npc, _, state)
        state[10] = { flee_window = w.now, flee_count = 3 }
    end })
    t.eq(st.flee, nil, "seeing it coming counts towards the three runs a minute")
end

do
    local function told_to_run(opts)
        opts = opts or {}
        local w, flee, npc, ghost, state = setup()
        w.G.db.storage[10] = { active_scheme = "walker", state_mgr = {
            target_state = "panic",
            planner = { initialized = function() return true end, current_action_id = function() return 4 end },
            animation = { states = { current_state = "sit_2", anim_marker = 2 } },
            animstate = { states = {} },
        } }
        if opts.setup then opts.setup(w, npc) end
        w:clear_log()
        flee.start_flee(npc, ghost)
        local act = runner(w, flee, npc)
        npc.motivation_action_manager = nil
        act:initialize()
        act:execute()
        local eva = flee.evaluator_nda_flee("eva")
        eva.object = npc
        for i = 1, opts.ticks or 11 do
            if opts.each then opts.each(npc, i) end
            eva:evaluate()
            w:advance(100)
        end
        return w, state[10].flee, npc
    end

    local w = told_to_run()
    t.eq(w:count("%[FROZEN%] %[npc%] hasn't moved"), 2, "someone told to run who stays put is logged twice a second")
    t.eq(w:count("hasn't moved 0.5s into running from %[ghost1%]"), 1, "starting half a second in")
    t.eq(w:count("step=4 anim=sit_2/2 animstate=none/free weapon_locked=false turning=false"), 2, "with what is holding them")
    t.eq(w:count("spot=%d+%.%dm spot_ok=true"), 2, "and whether they have somewhere to go")
    t.eq(told_to_run({ each = function(npc, i) npc._pos = vec(2 + i * 0.3, 0, 0) end }):count("FROZEN"), 0, "but not someone who runs")
    t.eq(told_to_run({ setup = function(w) w.G.db.storage[10] = nil end }):count("FROZEN"), 2, "a stalker without a state manager is fine")
    t.eq(told_to_run():count("PCALL_FAIL"), 0, "without errors")
    t.eq(told_to_run({ setup = function(w)
        w.settings.debug_mode = false
        w:mod("core").update_mcm_cache()
    end }):count("FROZEN"), 0, "nothing with Debug Mode off")
end

do
    local function run(anim, animstate, mgr)
        local w, flee, npc, ghost = setup()
        npc._turning, npc._mental, npc._body, npc._move = true, H.anim.free, H.move.crouch, H.move.walk
        w.G.db.storage[10] = { active_scheme = "walker", state_mgr = mgr ~= false and {
            animation = { states = anim or {} }, animstate = { states = animstate or {} },
        } or nil }
        flee.start_flee(npc, ghost)
        local act = runner(w, flee, npc)
        act:initialize()
        act:execute()
        return npc, act, w
    end

    local npc, act, w = run()
    t.eq(npc._state, "panic", "a stalker who is still turning is told to panic")
    t.eq(npc._mental, H.anim.panic, "and panics without finishing the turn")
    t.eq(npc._move, H.move.run, "already running")
    t.eq(npc._body, H.move.standing, "and upright")
    act:finalize()
    t.ok(npc._mental == H.anim.free and npc._move == H.move.walk, "afterwards it calms down")

    npc = run({ current_state = "sit_2" })
    t.ok(npc._state == "panic" and npc._move == H.move.walk, "someone sitting gets up before running")
    t.eq(npc._mental, H.anim.free, "and isn't rushed")
    npc = run({ anim_marker = 2 })
    t.eq(npc._move, H.move.walk, "so does someone in the middle of getting up")
    npc = run(nil, { current_state = "sit" })
    t.eq(npc._move, H.move.walk, "or settled in a pose")

    npc, act, w = run({ current_state = "sit_2" })
    w.G.db.storage[10].state_mgr.animation.states.current_state = nil
    act:execute()
    t.eq(npc._move, H.move.run, "and runs once the animation is over")
    npc, act, w = run(nil, nil, false)
    t.eq(npc._move, H.move.run, "a stalker without a state manager runs too")
    t.eq(w:count("PCALL_FAIL"), 0, "without errors")
end

t.done()
