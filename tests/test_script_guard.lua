local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("script_guard")

local function action()
    return { pre = {}, add_precondition = function(self, p) self.pre[#self.pre + 1] = p end }
end

local function setup(settings)
    local w = H.new({ settings = settings })
    w.common_calls, w.help_calls = 0, 0
    w.G.modules = {
        add_common_precondition = function() w.common_calls = w.common_calls + 1 end,
    }
    w.G.xr_logic = {
        assign_storage_and_bind = function(npc, ini, scheme, section, temp)
            if temp and temp.nested then
                w.G.xr_logic.assign_storage_and_bind(temp.nested, ini, "walker", section, {})
            end
            w.G.modules.add_common_precondition(scheme, temp and temp.action)
            return "storage"
        end,
    }
    w.G.xr_help_wounded = {
        add_to_binder = function() w.help_calls = w.help_calls + 1 end,
    }
    w:mod("script_guard").on_game_start()
    return w
end

local function bind(w, npc, scheme, extra)
    local temp = { action = action() }
    for k, v in pairs(extra or {}) do temp[k] = v end
    local result = w.G.xr_logic.assign_storage_and_bind(npc, nil, scheme, "sec", temp)
    return temp.action, result
end

do
    local w = setup()
    local plain = w:npc({ id = 10 })
    local act, result = bind(w, plain, "walker")
    t.eq(#act.pre, 1, "a walker action gets one precondition")
    t.ok(act.pre[1].id == H.ids.property_anomaly and act.pre[1].value == false, "it requires no anomaly")
    t.eq(result, "storage", "the original bind result is returned")
    t.eq(w.common_calls, 1, "the original precondition function still runs")

    t.eq(#bind(w, plain, "companion").pre, 0, "companion scheme is left alone")

    local story = w:npc({ id = 11 })
    w.story[11] = "esc_someone"
    t.eq(#bind(w, story, "walker").pre, 0, "a story NPC is left alone")

    local trader = w:npc({ id = 12 })
    trader._trader = true
    t.eq(#bind(w, trader, "walker").pre, 0, "a trader is left alone")

    local mutant = w:npc({ id = 13 })
    mutant._stalker = false
    t.eq(#bind(w, mutant, "walker").pre, 0, "a non-stalker is left alone")

    local loose = action()
    w.G.modules.add_common_precondition("walker", loose)
    t.eq(#loose.pre, 0, "a call outside a bind adds nothing")

    w.G.xr_logic.assign_storage_and_bind(plain, nil, "walker", "sec", {})
    t.ok(true, "a bind with no action is tolerated")

    local inner = w:npc({ id = 14 })
    w.story[14] = "esc_other"
    local outer_action = bind(w, plain, "patrol", { nested = inner })
    t.eq(#outer_action.pre, 1, "a nested bind restores the outer NPC")

    w:mod("script_guard").on_game_start()
    local before = w.common_calls
    bind(w, plain, "walker")
    t.eq(w.common_calls - before, 1, "installing twice wraps once")
end

do
    local w = setup({ engine_avoidance = false })
    t.eq(#bind(w, w:npc({ id = 10 }), "walker").pre, 0, "nothing is added with engine avoidance off")
end

do
    local w = setup({ mod_enabled = false })
    t.eq(#bind(w, w:npc({ id = 10 }), "walker").pre, 0, "nothing is added with the mod off")
end

do
    local w = setup()
    local plain = w:npc({ id = 10 })
    local temp = { action = action() }
    w.G.xr_help_wounded.add_to_binder(plain, nil, "help_wounded", "sec", {}, temp)
    t.eq(#temp.action.pre, 1, "the help-wounded action gets the precondition")
    t.eq(w.help_calls, 1, "the original help-wounded binder still runs")

    local story = w:npc({ id = 11 })
    w.story[11] = "esc_someone"
    temp = { action = action() }
    w.G.xr_help_wounded.add_to_binder(story, nil, "help_wounded", "sec", {}, temp)
    t.eq(#temp.action.pre, 0, "a story NPC's help-wounded action is left alone")

    w.G.xr_help_wounded.add_to_binder(plain, nil, "help_wounded", "sec", {}, {})
    w.G.xr_help_wounded.add_to_binder(plain, nil, "help_wounded", "sec", {}, nil)
    t.eq(w.help_calls, 4, "a binder call with no action is tolerated")
end

local function has(act, id)
    for _, p in ipairs(act.pre) do
        if p.id == id and p.value == false then return true end
    end
    return false
end

local function guards(act)
    local n = 0
    for _, p in ipairs(act.pre) do
        if p.id == H.ids.property_anomaly then n = n + 1 end
    end
    return n
end

local function campfire_setup(settings, binder)
    local w = H.new({ settings = settings })
    w.campfire_calls = 0
    w.G.modules = { add_common_precondition = function() end }
    w.G.xr_logic = {
        assign_storage_and_bind = function(npc, ini, scheme, section, temp)
            local st = {}
            w.G.xr_campfire_point.add_to_binder(npc, ini, scheme, section, st, temp)
            return st
        end,
    }
    w.G.xr_campfire_point = {
        add_to_binder = binder or function(npc, ini, scheme, section, st)
            w.campfire_calls = w.campfire_calls + 1
            w.act = action()
            st.actions = { [w.act] = true }
        end,
    }
    w:mod("script_guard").on_game_start()
    return w
end

local function bind_campfire(w, npc)
    return w.G.xr_logic.assign_storage_and_bind(npc, nil, "campfire_point", "sec")
end

do
    local w = campfire_setup()
    bind_campfire(w, w:npc({ id = 10 }))
    t.eq(guards(w.act), 1, "a campfire action gets one precondition")
    t.ok(has(w.act, H.ids.property_anomaly), "the campfire action requires no anomaly")
    t.eq(w.campfire_calls, 1, "the original campfire binder still runs")

    w.story[11] = "bar_someone"
    bind_campfire(w, w:npc({ id = 11 }))
    t.eq(guards(w.act), 0, "a story NPC's campfire action is left alone")

    w:mod("script_guard").on_game_start()
    bind_campfire(w, w:npc({ id = 12 }))
    t.eq(guards(w.act), 1, "installing twice guards a campfire action once")
end

do
    local w = campfire_setup({ engine_avoidance = false })
    bind_campfire(w, w:npc({ id = 10 }))
    t.eq(guards(w.act), 0, "a campfire action is left alone with engine avoidance off")
end

do
    local w = campfire_setup({ mod_enabled = false })
    bind_campfire(w, w:npc({ id = 10 }))
    t.eq(guards(w.act), 0, "a campfire action is left alone with the mod off")
end

do
    local w = campfire_setup(nil, function() end)
    bind_campfire(w, w:npc({ id = 10 }))
    t.ok(true, "a campfire bind that creates no action is tolerated")
end

do
    local w, act
    w = campfire_setup(nil, function(npc, ini, scheme, section, st)
        act = action()
        st.actions = { [act] = true }
        w.G.modules.add_common_precondition(scheme, act)
    end)
    bind_campfire(w, w:npc({ id = 10 }))
    t.eq(guards(act), 1, "a campfire script that uses the common preconditions is guarded once")
end

do
    local w = H.new()
    w.G.modules = { add_common_precondition = function() end }
    w.G.xr_logic = { assign_storage_and_bind = function() end }
    local camper_calls, fire_calls = 0, 0
    w.G.xr_camper = {
        add_to_binder = function(npc, ini, scheme, section, st)
            camper_calls = camper_calls + 1
            w.act = action()
            st.actions = { [w.act] = true }
        end,
    }
    w.G.axr_turn_on_campfire = {
        add_to_binder = function(npc, ini, scheme, section, st, temp)
            fire_calls = fire_calls + 1
            if not npc._skip then temp.action = action() end
        end,
    }
    w:mod("script_guard").on_game_start()
    local plain, story, skipped = w:npc({ id = 10 }), w:npc({ id = 11 }), w:npc({ id = 12 })
    w.story[11] = "bar_someone"
    skipped._skip = true

    w.G.xr_camper.add_to_binder(plain, nil, "camper", "sec", {})
    t.eq(guards(w.act), 1, "a camper action gets one precondition")
    t.ok(has(w.act, H.ids.property_anomaly), "the camper action requires no anomaly")
    t.eq(camper_calls, 1, "the original camper binder still runs")
    w.G.xr_camper.add_to_binder(story, nil, "camper", "sec", {})
    t.eq(guards(w.act), 0, "a story NPC's camper action is left alone")

    local temp = {}
    w.G.axr_turn_on_campfire.add_to_binder(plain, nil, "turn_on_campfire", "sec", {}, temp)
    t.eq(#temp.action.pre, 1, "a campfire-lighting action gets one precondition")
    t.eq(fire_calls, 1, "the original campfire-lighting binder still runs")
    temp = {}
    w.G.axr_turn_on_campfire.add_to_binder(story, nil, "turn_on_campfire", "sec", {}, temp)
    t.eq(#temp.action.pre, 0, "a story NPC's campfire-lighting action is left alone")
    w.G.axr_turn_on_campfire.add_to_binder(skipped, nil, "turn_on_campfire", "sec", {}, {})
    t.eq(fire_calls, 3, "a campfire-lighting bind that creates no action is tolerated")
end

do
    local w = H.new()
    w.G.modules = { add_common_precondition = function() end }
    w.G.xr_logic = { assign_storage_and_bind = function() end }
    local calls = 0
    w.G.axr_beh = {
        add_to_binder = function(npc, ini, scheme, section, st)
            calls = calls + 1
            w.act = action()
            st.actions = { [w.act] = true }
        end,
    }
    local flee = w:mod("flee")
    w:mod("script_guard").on_game_start()
    w.G.axr_beh.add_to_binder(w:npc({ id = 10 }), nil, "beh", "sec", {})
    t.eq(guards(w.act), 1, "a beh job gives way to backing out of an anomaly")
    t.ok(has(w.act, flee.evaid) and has(w.act, flee.wait_evaid), "and to running clear")
    t.eq(calls, 1, "the original beh binder still runs")

    w.G.axr_beh.add_to_binder(w:npc({ id = 11, info = { "npcx_is_companion" } }), nil, "beh", "sec", {})
    t.eq(guards(w.act), 0, "a companion's beh action is left alone")

    w.story[12] = "bar_someone"
    w.G.axr_beh.add_to_binder(w:npc({ id = 12 }), nil, "beh", "sec", {})
    t.eq(guards(w.act), 0, "and so is a story NPC's")
end

do
    local w = H.new()
    w.G.modules = { add_common_precondition = function() end }
    w.G.xr_logic = { assign_storage_and_bind = function() end }
    local calls = 0
    local function binder()
        return { add_to_binder = function(npc, ini, scheme, section, st, temp)
            calls = calls + 1
            if not npc._skip then temp.action = action() end
        end }
    end
    w.G.xr_gather_items = binder()
    w.G.xr_corpse_detection = binder()
    local flee = w:mod("flee")
    w:mod("script_guard").on_game_start()
    w.story[22] = "bar_someone"

    for _, job in ipairs({
        { "xr_gather_items", "gather_items", "picking up an item" },
        { "xr_corpse_detection", "corpse_detection", "looting a body" },
    }) do
        local function bind(npc)
            local temp = {}
            w.G[job[1]].add_to_binder(npc, nil, job[2], "sec", {}, temp)
            return temp.action
        end
        t.eq(guards(bind(w:npc({ id = 20 }))), 1, job[3] .. " gives way to backing out of an anomaly")
        t.eq(guards(bind(w:npc({ id = 21, info = { "npcx_is_companion" } }))), 0,
            job[3] .. " is left alone for a companion")
        t.eq(guards(bind(w:npc({ id = 22 }))), 0, job[3] .. " is left alone for a story NPC")
        local zombie = w:npc({ id = 23 })
        zombie._skip = true
        t.eq(bind(zombie), nil, job[3] .. " without an action is tolerated")
    end
    t.eq(calls, 8, "the original binders still run")

    local temp = {}
    w.G.xr_gather_items.add_to_binder(w:npc({ id = 20 }), nil, "gather_items", "sec", {}, temp)
    t.ok(has(temp.action, flee.evaid) and has(temp.action, flee.wait_evaid),
        "picking up an item gives way to running clear")
    temp = {}
    w.G.xr_corpse_detection.add_to_binder(w:npc({ id = 20 }), nil, "corpse_detection", "sec", {}, temp)
    t.ok(not has(temp.action, flee.evaid), "looting gets its run-clear condition from the flee scheme only")
end

do
    local w = H.new()
    w.G.xr_logic = { assign_storage_and_bind = function() end }
    w.G.modules = { add_common_precondition = function(_, act) w:mod("flee").npc_add_precondition(act) end }
    local flee = w:mod("flee")
    local uses_common = false
    local function pose()
        return { add_to_binder = function(npc, ini, scheme, section, st, temp)
            temp.action = action()
            if uses_common then w.G.modules.add_common_precondition(scheme, temp.action) end
        end }
    end
    w.G.ap_ext_flavor, w.G.xagna_scheme_pda_idle = pose(), pose()
    w:mod("script_guard").on_game_start()
    local plain, story = w:npc({ id = 10 }), w:npc({ id = 11 })
    w.story[11] = "bar_someone"

    for _, name in ipairs({ "ap_ext_flavor", "xagna_scheme_pda_idle" }) do
        local temp = {}
        w.G[name].add_to_binder(plain, nil, name, "sec", {}, temp)
        t.eq(guards(temp.action), 1, name .. " gives way to backing out of an anomaly")
        t.ok(has(temp.action, flee.evaid) and has(temp.action, flee.wait_evaid), "and to running from a moving one")
        temp = {}
        w.G[name].add_to_binder(story, nil, name, "sec", {}, temp)
        t.eq(guards(temp.action), 0, "but not for a story NPC")
    end

    uses_common = true
    local temp = {}
    w.G.ap_ext_flavor.add_to_binder(plain, nil, "ap_flavor", "sec", {}, temp)
    t.eq(#temp.action.pre, 2, "nothing is added twice if it starts using the common preconditions")
end

do
    local w = H.new()
    w.G.stalker_ids = {}
    local original = function() return "storage" end
    w.G.modules = { add_common_precondition = function() end }
    w.G.xr_logic = { assign_storage_and_bind = original }
    w:mod("script_guard").on_game_start()
    t.ok(w.G.xr_logic.assign_storage_and_bind == original, "nothing is wrapped when the engine lacks the anomaly property")
end

t.done()
