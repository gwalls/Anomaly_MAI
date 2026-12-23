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
