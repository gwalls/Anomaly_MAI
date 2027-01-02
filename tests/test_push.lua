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
    w:anomaly({ id = 1, name = "zone_a", pos = vec(5, 0, 0) })
    w:mod("cache").ensure_cache()
    npc._restr = { "zone_a" }
    push.enter_push_through(npc, st, "test", true)
    t.eq(npc:in_restrictions(), "zone_a", "a short dash keeps the engine's blocks")
    st.walked = 8
    push.enter_push_through(npc, st, "test", false)
    t.eq(npc:in_restrictions(), "zone_a", "so does a field sprint by an NPC that was walking about")
    st.walked = 0.4
    push.enter_push_through(npc, st, "test", false)
    t.eq(npc:in_restrictions(), "", "one that couldn't move at all gets them lifted")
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
    local w, push, npc, st = setup()
    w:actor(vec(100, 0, 0))
    local pos = vec(0, 0, 0)
    push.track_motion(st, pos, w.now)
    push.count_motion(npc)
    for _ = 1, 4 do w:advance(500); push.count_motion(npc) end
    push.track_motion(st, pos, w.now)
    t.eq(st.motion, 400, "a distant NPC is given a tenth of a second per update")
    t.eq(st.pace, 0.2, "a fifth of its normal pace")
    for _ = 1, 40 do w:advance(50); push.count_motion(npc) end
    push.track_motion(st, pos, w.now)
    t.eq(st.pace, 1, "frequent updates are full pace")
    w:advance(2000)
    push.track_motion(st, vec(90, 0, 0), w.now)
    t.eq(st.pace, 1, "so is being near the player")
    w:advance(2000)
    push.track_motion(st, pos, w.now)
    t.eq(st.pace, 0, "no updates is no motion")
    push.count_motion(w:npc({ id = 12, name = "unknown" }))
    t.eq(w:mod("state").npc_state[12], nil, "an NPC the mod isn't tracking is skipped")
end

do
    local w, push, npc = setup()
    w:actor(vec(200, 0, 0))
    local function run(pace, speed, seconds, parked_until)
        local st, stalled = {}, false
        for now = 0, seconds * 1000, 2000 do
            local pos = vec(speed(now), 0, 0)
            st.update_motion = 2000 * pace
            push.track_motion(st, pos, now)
            npc._target_move = now < (parked_until or 0) and MOVE.stand or nil
            stalled = push.avoidance_stalled(npc, st, pos, now, 40000) or stalled
        end
        return stalled, st
    end
    local function walk(v) return function(now) return now / 1000 * v end end
    t.eq(run(0.16, walk(0.2), 300), false, "a slowed walk is progress")
    t.eq(run(1, walk(0.1), 300), true, "the same crawl at full pace is not")
    t.eq(run(0.03, walk(0.036), 300), false, "nor is the slowest walk seen in game stuck")
    t.eq(run(0.16, walk(0), 44), true, "a distant NPC that doesn't move is stuck")
    t.eq(run(0, walk(0), 44), true, "even with hardly any updates")
    t.eq(run(0.16, function(now) return now % 4000 == 0 and 1.5 or 0 end, 90), true, "and so is one pacing on the spot")
    t.eq(run(0.16, walk(0), 100, 62000), false, "time spent parked still does not count")
    t.eq(run(0.16, walk(0), 106, 62000), true, "and the clock runs again afterwards")
end

do
    local w, push, npc, st = setup()
    w:anomaly({ id = 1, name = "zone_a", pos = vec(5, 0, 0) })
    w:mod("cache").ensure_cache()
    npc._restr = { "zone_a" }
    st.walked, st.needed = 0.4, 1.3
    push.enter_push_through(npc, st, "test", false)
    t.eq(npc:in_restrictions(), "zone_a", "a slowed NPC that did walk is not pinned")
    st.walked = 0.05
    push.enter_push_through(npc, st, "test", false)
    t.eq(npc:in_restrictions(), "", "one that didn't is")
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
