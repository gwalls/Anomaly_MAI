local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("avoidance")
local vec, MOVE = H.vec, H.move

local function setup(settings)
    local s = { debug_mode = true, rank_master_miss_chance = 0, combat_only_damage = false,
        walking_immunity = false, standing_immunity = false }
    for k, v in pairs(settings or {}) do s[k] = v end
    local w = H.new({ settings = s })
    w:mod("core").update_mcm_cache()
    w.near = w:anomaly({ id = 1, name = "zone_near", pos = vec(10, 0, 0) })
    w.far = w:anomaly({ id = 2, name = "zone_far", pos = vec(35, 0, 0) })
    local cache, avoid = w:mod("cache"), w:mod("avoidance")
    w.tick = function()
        cache.ensure_cache()
        local index = {}
        for _, a in ipairs(cache.get_anomalies()) do index[a.name] = a.pos end
        avoid.begin_tick(index)
    end
    w.tick()
    return w, avoid, w:mod("state").npc_state
end

local function touch(w, zone, npc)
    w:mod("damage").on_anomaly_before_activate(zone, npc, {})
end

do
    local w, avoid, state = setup()
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master" })
    avoid.update_npc_restrictions(npc, 30)
    t.eq(npc:in_restrictions(), "zone_near", "a zone in range is restricted when detection is certain")
    t.eq(w:count("invalidate_restrictions"), 1, "a close new zone forces a reroute")
    t.eq(npc._feel, true, "a solo stalker is its own scout and feels")
    t.eq(state[10].known_anomalies.zone_near.detected, true, "the detection is remembered")

    w:clear_log()
    avoid.update_npc_restrictions(npc, 30)
    t.eq(w:count("add_restrictions"), 0, "an unchanged set is not re-issued")

    npc._pos = vec(20, 0, 0)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(npc:in_restrictions(), "zone_near,zone_far", "a second zone coming into range is added")

    npc._pos = vec(200, 0, 0)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(npc:in_restrictions(), "", "restrictions are dropped away from every zone")
    t.eq(npc._feel, false, "and feel is switched off")
end

do
    local w, avoid = setup()
    local npc = w:npc({ id = 10, name = "npc", pos = vec(10, 0, 3.5), rank = "master" })
    npc._inside = true
    avoid.update_npc_restrictions(npc, 30)
    t.eq(npc:in_restrictions(), "zone_far", "a zone the NPC stands in is not restricted, others still are")
    t.eq(w:count("movement_enabled%(true%)"), 1, "movement is forced on inside a zone")

    npc._wounded = true
    w:clear_log()
    avoid.update_npc_restrictions(npc, 30)
    t.eq(w:count("movement_enabled"), 0, "but not for a wounded NPC")
end

do
    local w, avoid = setup({ engine_avoidance = false })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master" })
    avoid.update_npc_restrictions(npc, 30)
    t.eq(npc._feel, false, "feel stays off with engine avoidance off")
    t.eq(npc:in_restrictions(), "zone_near", "restrictions still apply")
end

do
    local w, avoid = setup()
    local camper = w:npc({ id = 10, name = "camper", pos = vec(0, 0, 0), rank = "master", scheme = "camper" })
    avoid.update_npc_restrictions(camper, 30)
    t.eq(camper:in_restrictions(), "", "a static post gets no restrictions")
end

do
    local w, avoid, state = setup()
    local camper = w:npc({ id = 10, name = "camper", pos = vec(10, 0, 1), scheme = "camper", move = MOVE.run })
    camper._enemy = {}
    camper._inside = true
    avoid.update_npc_restrictions(camper, 30)
    t.ok(not camper._feel, "a static post does not feel before it is hit")

    touch(w, w.near, camper)
    avoid.update_npc_restrictions(camper, 30)
    t.eq(camper._feel, true, "a static post feels after its first hit")
    t.eq(camper:in_restrictions(), "", "and still gets no restrictions")

    w:advance(2000)
    touch(w, w.near, camper)
    avoid.update_npc_restrictions(camper, 30)
    w:advance(1600)
    t.eq(state[10].push_through, nil, "a static post gets the hold before a sprint")

    camper._pos = vec(200, 0, 0)
    avoid.update_npc_restrictions(camper, 30)
    t.eq(camper._feel, false, "a static post stops feeling away from every zone")
end

do
    local w, avoid = setup({ engine_avoidance = false })
    local camper = w:npc({ id = 10, name = "camper", pos = vec(10, 0, 1), scheme = "camper" })
    touch(w, w.near, camper)
    avoid.update_npc_restrictions(camper, 30)
    t.ok(not camper._feel, "a hit static post does not feel with engine avoidance off")
end

do
    local w, avoid = setup()
    local companion = w:npc({ id = 10, name = "companion", pos = vec(10, 0, 1), scheme = "camper",
        info = { "npcx_is_companion" } })
    local zombie = w:npc({ id = 11, name = "zombie", pos = vec(10, 0, 1), scheme = "camper", community = "zombied" })
    for _, npc in ipairs({ companion, zombie }) do
        touch(w, w.near, npc)
        avoid.update_npc_restrictions(npc, 30)
        t.ok(not npc._feel, "a hit " .. npc:name() .. " is left alone")
    end
end

do
    local w, avoid, state = setup({ rank_novice_miss_chance = 100 })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(10, 0, 1), move = MOVE.run })
    npc._enemy = {}
    npc._inside = true

    avoid.update_npc_restrictions(npc, 30)
    touch(w, w.near, npc)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(w:count("first contact %-> discovered %[zone_near%]"), 1, "the first touch is a discovery")
    t.eq(state[10].contacted, true, "the victim is marked")
    t.eq(npc._feel, true, "and feels")
    t.eq(state[10].push_through, nil, "no sprint on first contact")

    for _ = 1, 3 do
        w:advance(2000)
        touch(w, w.near, npc)
        avoid.update_npc_restrictions(npc, 30)
    end
    t.eq(state[10].push_through, nil, "no sprint while the hold lasts")
    w:advance(2000)
    touch(w, w.near, npc)
    avoid.update_npc_restrictions(npc, 30)
    w:advance(1600)
    t.eq(state[10].push_through, true, "sprints once hits outlast the hold")
    t.eq(w:count("sprinting through %(in contact, single%)"), 1, "as an in-contact sprint")

    npc._pos = vec(10, 0, 20)
    npc._inside = false
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].push_through, nil, "the sprint ends clear of the zone")
    t.eq(w:count("cleared %(out of damage AoE%)"), 1, "and says so")
end

do
    local w, avoid, state = setup({ rank_novice_miss_chance = 100 })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(10, 0, 1) })
    npc._inside = true
    npc._wounded = true
    avoid.update_npc_restrictions(npc, 30)
    for _ = 1, 8 do
        touch(w, w.near, npc)
        avoid.update_npc_restrictions(npc, 30)
        w:advance(2000)
    end
    t.eq(state[10].push_through, nil, "a wounded NPC is never told to sprint")
    t.eq(w:count("sprinting through"), 0, "no sprint line for it")

    npc._wounded = false
    state[10].push_through = true
    state[10].push_through_single = true
    npc._wounded = true
    avoid.update_npc_restrictions(npc, 30)
    t.eq(w:count("wounded %-> sprint cancelled"), 1, "a sprint in progress is cancelled when the NPC goes down")
end

do
    local w, avoid, state = setup({ rank_novice_miss_chance = 100 })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(10, 0, 1), move = MOVE.stand })
    npc._inside = true
    npc._target_move = MOVE.stand
    avoid.update_npc_restrictions(npc, 30)
    touch(w, w.near, npc)
    avoid.update_npc_restrictions(npc, 30)
    w:advance(2000)
    touch(w, w.near, npc)
    avoid.update_npc_restrictions(npc, 30)
    w:advance(1600)
    t.eq(w:count("sprinting through"), 0, "an NPC parked inside a zone gets time to be walked out")
    w:advance(400)
    touch(w, w.near, npc)
    avoid.update_npc_restrictions(npc, 30)
    w:advance(1600)
    t.eq(w:count("sprinting through %(parked in zone, single%)"), 1, "and sprints if it is still there after that")
    t.eq(npc._feel, false, "without feel")

    for _ = 1, 4 do
        w:advance(2000)
        touch(w, w.near, npc)
        avoid.update_npc_restrictions(npc, 30)
    end
    t.eq(state[10].push_through, nil, "a sprint that moves nobody ends")
    t.eq(w:count("cleared %(stopped moving, still inside%)"), 1, "and the log says where")
    t.eq(npc._feel, true, "feel is back on so the engine can walk the NPC out")
end

do
    local w, avoid, state = setup()
    local push = w:mod("push")
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master" })
    push.enter_push_through(npc, state[10] or (function() state[10] = {} return state[10] end)(), "test", false)
    push.set_squad_running(npc)
    npc._path_done = true
    avoid.update_npc_restrictions(npc, 30)
    w:advance(4000)
    npc._path_done = false
    avoid.update_npc_restrictions(npc, 30)
    npc._path_done = true
    w:advance(4000)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].push_through, true, "a short stop does not end a field sprint")
    w:advance(6000)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].push_through, nil, "standing still does")
    t.eq(state[10].contacted, nil, "an NPC clear of the zones is not treated as a victim")
    t.eq(npc:in_restrictions(), "zone_near", "and avoids again")
end

do
    local w, avoid, state = setup({ shared_squad_memory = true, rank_novice_miss_chance = 100 })
    local scout = w:npc({ id = 10, name = "scout", pos = vec(0, 0, 0), rank = "master" })
    local mate = w:npc({ id = 11, name = "mate", pos = vec(0, 0, 2) })
    w:squad("s", { scout, mate })
    avoid.update_npc_restrictions(scout, 30)
    t.eq(avoid.squad_knows_anomaly(mate, "zone_near", w.now, 60000), true, "the squad knows what its scout found")
    t.eq(avoid.squad_knows_anomaly(mate, "zone_far", w.now, 60000), false, "but not what nobody found")
    t.eq(avoid.squad_knows_anomaly(scout, "zone_near", w.now, 60000), false, "an NPC's own memory does not count")
    avoid.update_npc_restrictions(mate, 30)
    t.eq(mate:in_restrictions(), "zone_near", "a squadmate adopts the discovery without rolling")
    t.eq(mate._feel, false, "only the scout feels")
    t.eq(avoid.squad_knows_anomaly(mate, "zone_near", w.now + 61000, 60000), false, "squad knowledge decays")
end

do
    local w, avoid, state = setup({ npc_stuck_timeout = 10 })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master" })
    for _ = 1, 7 do
        avoid.update_npc_restrictions(npc, 30)
        w:advance(2000)
    end
    t.eq(w:count("stalled: 12s without progress"), 1, "an NPC routing with no progress stalls")
    t.eq(w:count("stalled: .* feel=true action=alife/0 move=walk target=walk"), 1, "the line says what it was doing")
    t.eq(state[10].push_through, true, "and it sprints through the field")
    t.eq(state[10].push_through_single, nil, "in field mode")
    t.eq(w:count("stalled: .* pos=%[0.0, 0.0, 0.0%] moved=0.0 walked=0.0 nearest=%[zone_near%] dist=10.0 blocked=true"), 1,
        "with where it is, how far it got and the nearest zone")

    for i = 1, 12 do
        npc._pos = vec((i % 2) * 3, 0, 0)
        avoid.update_npc_restrictions(npc, 30)
        w:advance(2000)
    end
    local line = w:lines("stuck in field mode")[1] or ""
    t.ok(line:find("nearest=[zone_near]", 1, true) and line:find("blocked=false", 1, true), "a stuck sprint reports the same details")
    t.ok((tonumber(line:match("walked=([%d.]+)")) or 0) > (tonumber(line:match("moved=([%d.]+)")) or 99),
        "pacing shows as walking further than it moved")
end

do
    local w, avoid, state = setup({ rank_novice_miss_chance = 100 })
    local npc = w:npc({ id = 10, name = "npc", pos = vec(10, 0, 1), scheme = "walker" })
    npc._inside = true
    npc._action = 3865
    avoid.update_npc_restrictions(npc, 30)
    for i = 0, 3 do
        if i > 0 then w:advance(1000) end
        touch(w, w.near, npc)
        w:advance(80)
        touch(w, w.near, npc)
        if i % 2 == 0 then avoid.update_npc_restrictions(npc, 30) end
    end
    t.eq(state[10].flee, nil, "a patroller gets time to be backed out")
    t.eq(w:count("walked_in=1 pos=%[10.0, 0.0, 1.0%]"), 1, "the log counts the first step in")
    t.eq(w:count("walked_in=2"), 1, "and each return since the last line")
    npc._action, npc._sub_action = H.ids.action_anomaly_planner, H.ids.get_out_of_anomaly
    w:advance(1000)
    touch(w, w.near, npc)
    t.eq(state[10].entries, 1, "but not touches while the engine is backing it out")
    w:advance(1000)
    touch(w, w.near, npc)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].flee and state[10].flee.still, true, "then runs clear if the route keeps leading back in")
    w:advance(2000)
    t.ok(not state[10].push_through and w:count("sprinting through") == 0, "instead of sprinting")
    t.eq(npc._feel, true, "and goes on avoiding")
end

do
    local w, avoid, state = setup()
    local npc = w:npc({ id = 10, name = "npc", pos = vec(10, 0, 1) })
    local st = { hit_streak_start = w.now - 4000, last_anomaly = { name = "zone_near" }, feel_on = true }
    avoid.log_contact_state(npc, st, npc._pos, w.now)
    t.eq(w:count("%[CONTACT%] %[npc%] zone=%[zone_near%] dist=1.0 .* hits_for=4.0s hp=1.00"), 1,
        "the contact line reports the zone, distance and hit streak")
    avoid.begin_tick({})
    avoid.log_contact_state(npc, st, npc._pos, w.now)
    t.eq(w:count("zone=%[zone_near%] dist=%?"), 1, "distance is unknown for a zone that is not cached")
end

do
    local function pace(arrives)
        local w, avoid, state = setup({ npc_stuck_timeout = 10 })
        local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master", scheme = "walker" })
        local mgr = { last_index = 0 }
        w.G.db.storage[10].move_mgr = mgr
        for i = 1, 40 do
            npc._pos = vec((i % 4 < 2) and 0 or 4, 0, 0)
            if arrives and i % 2 == 0 then mgr.last_index = 1 - mgr.last_index end
            avoid.update_npc_restrictions(npc, 30)
            w:advance(2000)
        end
        return w, npc, state[10]
    end
    local w, npc, st = pace(true)
    t.eq(w:count("stalled:"), 0, "an NPC pacing a short patrol is not stuck")
    t.eq(npc._move, MOVE.walk, "and keeps walking")
    t.eq(npc:in_restrictions(), "zone_near", "and keeps avoiding")
    w, npc, st = pace(false)
    t.eq(w:count("stalled:"), 1, "one moving the same way without arriving anywhere is")
    t.eq(st.push_through, true, "and sprints")
end

do
    local w, avoid, state = setup()
    local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master", scheme = "walker" })
    local mgr = { last_index = 0 }
    w.G.db.storage[10].move_mgr = mgr
    local push = w:mod("push")
    avoid.update_npc_restrictions(npc, 30)
    push.enter_push_through(npc, state[10], "test", false)
    push.set_squad_running(npc)
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].push_through, true, "a field sprint goes on between waypoints")
    npc._pos = vec(10, 0, 0)
    mgr.last_index = 1
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].push_through, true, "a waypoint inside an anomaly does not end it")
    npc._pos = vec(0, 0, 0)
    mgr.last_index = 2
    avoid.update_npc_restrictions(npc, 30)
    t.eq(state[10].push_through, nil, "a waypoint clear of anomalies does")
    t.eq(w:count("cleared %(reached waypoint%)"), 1, "and the log says why")
    t.eq(npc._move, MOVE.walk, "the NPC walks again")
    t.eq(npc:in_restrictions(), "zone_near", "and avoids again")
end

do
    local function stand(opts)
        local w, avoid, state = setup()
        w:actor(vec(0, 0, 0))
        local npc = w:npc({ id = 10, name = "npc", pos = vec(0, 0, 0), rank = "master", scheme = "camper" })
        w.G.db.storage[10].camper = { path_walk = opts.path or "post_walk" }
        local points = { [0] = opts.post or vec(50, 0, 0) }
        w.G.level.patrol_path_exists = function(name) return name == "post_walk" end
        w.G.patrol = function()
            return {
                count = function() return 1 end,
                point = function(_, i) return points[i] end,
                level_vertex_id = function() return 77 end,
                game_vertex_id = function() return opts.far_level and 2 or 1 end,
            }
        end
        npc.accessible = function(_, v) return v ~= 77 end
        npc.game_vertex_id = function() return 1 end
        w.G.db.actor.game_vertex_id = npc.game_vertex_id
        w.G.game_graph = function()
            return { vertex = function(_, id) return { level_id = function() return id end } end }
        end
        for i = 1, opts.ticks or 32 do
            if opts.each then opts.each(npc, i, w) end
            avoid.update_npc_restrictions(npc, 30)
            w:advance(2000)
        end
        return w
    end
    local w = stand({})
    t.eq(w:count("%]%[STANDING%] %[npc%] in place for 60s, 50m from %[post_walk%]"), 1,
        "a stalker who stays in place short of its post is logged")
    t.eq(w:count("post_blocked=true.*zones_blocked=0 avoiding=false"), 1, "with what is in the way")
    t.eq(stand({ ticks = 65 }):count("STANDING"), 2, "once a minute")
    t.eq(stand({ far_level = true }):count("post_blocked=false"), 1, "a post on another level isn't tested")
    t.eq(stand({ post = vec(3, 0, 0) }):count("STANDING"), 0, "not one at its post")
    t.eq(stand({ path = "missing" }):count("STANDING"), 0, "or without a path")
    t.eq(stand({ each = function(npc, i) npc._pos = vec(i % 2 * 5, 0, 0) end }):count("STANDING"), 0, "or on the move")
    t.eq(stand({ each = function(npc) npc._wounded = true end }):count("STANDING"), 0, "or wounded")
    t.eq(stand({ each = function(npc) npc._enemy = {} end }):count("STANDING"), 0, "or in a fight")
    t.eq(stand({ each = function(npc) npc._community = "zombied" end }):count("STANDING"), 0,
        "or left alone by the mod")

    local function new_job(_, i, w)
        w.G.db.storage[10].camper.path_walk = i < 25 and "old_walk" or "post_walk"
    end
    t.eq(stand({ each = new_job }):count("STANDING"), 0, "a new job restarts the clock")
    t.eq(stand({ each = new_job, ticks = 56 }):count("in place for 60s"), 1, "which then runs as usual")
end

t.done()
