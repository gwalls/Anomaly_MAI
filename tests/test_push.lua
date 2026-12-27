local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("push")
local vec, MOVE = H.vec, H.move

local function setup()
    local w = H.new({ settings = { debug_mode = true } })
    w:mod("core").update_mcm_cache()
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0) })
    local mate = w:npc({ id = 11, name = "mate" })
    local squad = w:squad("s", { npc, mate })
    local st = {}
    w:mod("state").npc_state[10] = st
    return w, w:mod("push"), npc, st, squad
end

do
    local w, push, npc, st = setup()
    push.set_npc_feel(npc, st, true)
    push.set_npc_feel(npc, st, true)
    t.eq(w:count("set_enable_anomalies_pathfinding%(true%)"), 1, "feel is only sent to the engine on change")
    t.eq(st.feel_on, true, "feel state is remembered")
    push.set_npc_feel(npc, st, false)
    t.eq(npc._feel, false, "feel can be switched off")
end

do
    local w, push, npc, st, squad = setup()
    st.restrictions = { "zone_a" }
    st.own_restrictions = { "zone_a" }
    npc._restr = { "zone_a" }
    st.contacted = true
    push.set_npc_feel(npc, st, true)

    push.enter_push_through(npc, st, "test", true)
    t.ok(st.push_through == true and st.push_through_single == true, "single mode is recorded")
    t.eq(npc:in_restrictions(), "", "restrictions are dropped")
    t.eq(npc._feel, false, "feel is dropped")
    t.eq(st.contacted, nil, "contact state is cleared")
    t.eq(st.pre_push_run, false, "remembers the NPC was walking")

    push.set_squad_running(npc)
    t.eq(npc._move, MOVE.run, "the NPC is set running")
    t.eq(squad.rush_to_target, true, "the squad is set to rush")

    push.exit_push_through(npc, st)
    t.eq(st.push_through, nil, "push-through ends")
    t.eq(squad.rush_to_target, false, "the squad stops rushing")
    t.eq(npc._move, MOVE.walk, "an NPC that was walking walks again")

    npc._move = MOVE.run
    push.enter_push_through(npc, st, "test", false)
    t.eq(st.push_through_single, nil, "field mode is recorded")
    push.exit_push_through(npc, st)
    t.eq(npc._move, MOVE.run, "an NPC that was already running keeps running")

    w.G.db.storage[10] = { state_mgr = { target_state = "guard" } }
    for _, was in ipairs({ MOVE.walk, MOVE.run }) do
        npc._move = was
        push.enter_push_through(npc, st, "test", false)
        push.set_squad_running(npc)
        push.exit_push_through(npc, st)
        t.eq(npc._move, MOVE.stand, "a guard who arrived at the post is left standing")
    end
    w.G.db.storage[10] = { state_mgr = { target_state = "patrol" } }
    npc._move = MOVE.walk
    push.enter_push_through(npc, st, "test", false)
    push.set_squad_running(npc)
    push.exit_push_through(npc, st)
    t.eq(npc._move, MOVE.walk, "someone on patrol walks on")
end

do
    local w, push, npc, st = setup()
    push.request_push_through(npc, st, "test", true)
    t.eq(st.push_through, true, "commits at once when not feeling")

    local w2, push2, npc2, st2 = setup()
    push2.set_npc_feel(npc2, st2, true)
    push2.request_push_through(npc2, st2, "test", true)
    t.eq(st2.push_through, nil, "waits when the NPC was feeling")
    t.eq(w2:count("commit deferred"), 1, "and says so")
    w2:advance(1600)
    t.eq(st2.push_through, true, "commits after the delay")

    local w3, push3, npc3, st3 = setup()
    npc3._wounded = true
    push3.request_push_through(npc3, st3, "test", true)
    t.eq(st3.push_through, nil, "a wounded NPC is never committed")

    local w4, push4, npc4, st4 = setup()
    push4.set_npc_feel(npc4, st4, true)
    push4.request_push_through(npc4, st4, "test", true)
    npc4._alive = false
    w4:advance(1600)
    t.eq(st4.push_through, nil, "an NPC that died during the delay is not committed")
end

do
    local w, push, npc, st = setup()
    local pos = vec(0, 0, 0)
    t.eq(push.stuck_since(st, "a", "t", pos, 0), false, "the first call anchors")
    t.eq(push.stuck_since(st, "a", "t", pos, 39000), false, "not stuck before the timeout")
    t.eq(push.stuck_since(st, "a", "t", pos, 41000), true, "stuck after the timeout")
    t.eq(push.stuck_since(st, "a", "t", vec(9, 0, 0), 42000), false, "progress re-anchors")
    t.eq(st.t, 42000, "with the new time")
end

do
    local w, push, npc, st = setup()
    local pos = vec(0, 0, 0)
    local stalled = false
    for now = 0, 40000, 2000 do stalled = push.avoidance_stalled(npc, st, pos, now, 40000) end
    t.eq(stalled, false, "not stalled at exactly the timeout")
    t.eq(push.avoidance_stalled(npc, st, pos, 42000, 40000), true, "stalled past the timeout with no progress")

    st = {}
    npc._target_move = MOVE.stand
    for now = 0, 60000, 2000 do stalled = push.avoidance_stalled(npc, st, pos, now, 40000) end
    t.eq(stalled, false, "a parked NPC never stalls")
    npc._target_move = nil
    for now = 62000, 100000, 2000 do stalled = push.avoidance_stalled(npc, st, pos, now, 40000) end
    t.eq(stalled, false, "time spent parked does not count")
    t.eq(push.avoidance_stalled(npc, st, pos, 104000, 40000), true, "the clock runs again once travelling")

    st = {}
    npc._move, npc._target_move = MOVE.stand, MOVE.walk
    w.G.db.storage[10] = { state_mgr = { target_state = "guard" } }
    stalled = false
    for now = 0, 400000, 2000 do stalled = push.avoidance_stalled(npc, st, pos, now, 40000) or stalled end
    t.eq(stalled, false, "a guard at the post never stalls")
    w.G.db.storage[10] = { state_mgr = { target_state = "patrol" } }
    for now = 402000, 444000, 2000 do stalled = push.avoidance_stalled(npc, st, pos, now, 40000) end
    t.eq(stalled, true, "one pinned on patrol still does")
    npc._move, npc._target_move = MOVE.walk, nil
    w.G.db.storage[10] = nil

    st = {}
    local x = 0
    for now = 0, 78000, 2000 do
        x = (x == 0) and 9 or 0
        stalled = push.avoidance_stalled(npc, st, vec(x, 0, 0), now, 40000)
    end
    t.eq(stalled, false, "pacing resets the soft clock")
    t.eq(push.avoidance_stalled(npc, st, vec(0, 0, 0), 82000, 40000), true, "the hard ceiling still catches pacing")
end

do
    local w, push, npc, st, squad = setup()
    st.restrictions = { "zone_a" }
    st.own_restrictions = { "zone_a" }
    npc._restr = { "zone_a" }
    st.took_damage = true
    st.contacted = true
    push.set_npc_feel(npc, st, true)
    push.enter_push_through(npc, st, "test", false)
    squad.rush_to_target = true
    npc._damage = true

    push.reset_npc_anomaly_state(npc)
    t.eq(npc._damage, false, "engine damage flag is switched off")
    t.eq(npc._feel, false, "feel is switched off")
    t.eq(st.push_through, nil, "push-through is ended")
    t.eq(squad.rush_to_target, false, "squad rush is cleared")
    t.ok(st.took_damage == nil and st.contacted == nil, "contact state is cleared")
end

do
    local w, push, npc = setup()
    local st = {}
    for i = 0, 10 do push.avoidance_stalled(npc, st, vec((i % 2) * 3, 0, 0), i * 2000, 40000) end
    t.eq(st.walked, 30, "pacing adds up as distance walked")
    push.avoidance_stalled(npc, st, vec(9, 0, 0), 22000, 40000)
    t.eq(st.walked, 0, "progress restarts the distance walked")
    npc._target_move = MOVE.stand
    push.avoidance_stalled(npc, st, vec(12, 0, 0), 24000, 40000)
    npc._target_move = nil
    push.avoidance_stalled(npc, st, vec(13, 0, 0), 26000, 40000)
    t.eq(st.walked, 1, "distance covered while parked is not counted")

    st = {}
    push.stuck_since(st, "a", "t", vec(0, 0, 0), 0)
    push.stuck_since(st, "a", "t", vec(4, 0, 0), 2000)
    push.stuck_since(st, "a", "t", vec(0, 0, 0), 4000)
    t.eq(st.walked, 8, "distance is tracked while sprinting too")
end

do
    local w, push, npc = setup()
    local st = {}
    t.eq(push.reached_waypoint(npc, st), false, "an NPC with no storage has no waypoint")
    local mgr = {}
    w.G.db.storage[10] = { active_scheme = "walker", move_mgr = mgr }
    t.eq(push.reached_waypoint(npc, st), false, "nothing reached before the first waypoint")
    mgr.last_index = 0
    t.eq(push.reached_waypoint(npc, st), true, "arriving at a waypoint counts")
    t.eq(push.reached_waypoint(npc, st), false, "but only once")
    mgr.last_index = 1
    t.eq(push.reached_waypoint(npc, st), true, "the next waypoint counts again")
    mgr.last_index = nil
    t.eq(push.reached_waypoint(npc, st), false, "a new path is not an arrival")
    mgr.last_index = 1
    t.eq(push.reached_waypoint(npc, st), true, "the same index on a new path is")
end

do
    local w, push, npc = setup()
    local st, stalled = {}, false
    for now = 0, 200000, 2000 do
        stalled = stalled or push.avoidance_stalled(npc, st, vec(0, 0, 0), now, 40000, now % 10000 == 0)
    end
    t.eq(stalled, false, "arriving at waypoints holds off both clocks")
    t.eq(push.avoidance_stalled(npc, st, vec(0, 0, 0), 242000, 40000, false), true, "and they run again once it stops arriving")
end

do
    local w, push, npc, st = setup()
    local beh = { path_index = 1 }
    w.G.db.storage[10] = { active_scheme = "beh", beh = beh, move_mgr = { last_index = 7 } }
    push.reached_waypoint(npc, st)
    t.eq(push.reached_waypoint(npc, st), false, "a beh NPC on its way has not arrived")
    beh.am_i_reached = true
    t.eq(push.reached_waypoint(npc, st), true, "a beh NPC arrives at its post")
    t.eq(push.reached_waypoint(npc, st), false, "once")
    beh.am_i_reached = nil
    t.eq(push.reached_waypoint(npc, st), false, "leaving is not arriving")
    beh.am_i_reached = true
    t.eq(push.reached_waypoint(npc, st), true, "coming back to the same post is")
    beh.path_index, beh.am_i_reached = 2, nil
    t.eq(push.reached_waypoint(npc, st), true, "so is moving on to the next post between two checks")
end

t.done()
