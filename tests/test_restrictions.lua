local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("restrictions")
local vec = H.vec

local w = H.new()
local restr, state = w:mod("restrictions"), w:mod("state").npc_state

t.eq(restr.restriction_listed("a,b,c", "b"), true, "a listed name is found")
t.eq(restr.restriction_listed("ab,c", "a"), false, "a partial name does not match")
t.eq(restr.restriction_listed("", "a"), false, "an empty list has nothing")

local npc = w:npc({ id = 10, name = "npc" })
npc._restr = { "engine_zone" }
local st = {}
state[10] = st

restr.apply_npc_restrictions(npc, st, { "engine_zone", "zone_a", "zone_b" })
t.eq(npc:in_restrictions(), "engine_zone,zone_a,zone_b", "missing names are added")
t.eq(table.concat(st.own_restrictions, ","), "zone_a,zone_b", "a name already on the NPC is not taken as NDA's own")
t.eq(#st.restrictions, 3, "the full wanted set is remembered")

restr.apply_npc_restrictions(npc, st, { "zone_b" })
t.eq(npc:in_restrictions(), "engine_zone,zone_b", "a new set replaces NDA's old names")

restr.clear_npc_restrictions(npc)
t.eq(npc:in_restrictions(), "engine_zone", "clearing removes only NDA's own names")
t.ok(st.own_restrictions == nil and st.restrictions == nil, "and forgets them")
w:clear_log()
restr.clear_npc_restrictions(npc)
t.eq(w:count("remove_restrictions"), 0, "clearing with nothing to remove makes no engine call")

t.eq(restr.same_restriction_set({ "a", "b" }, { "b", "a" }), true, "order does not matter")
t.eq(restr.same_restriction_set({ "a", "b" }, { "a" }), false, "different sizes differ")
t.eq(restr.same_restriction_set({ "a", "b" }, { "a", "c" }), false, "different names differ")
t.eq(restr.same_restriction_set(nil, { "a" }), false, "nil never matches")

do
    local w3 = H.new({ settings = { debug_mode = true } })
    w3:mod("core").update_mcm_cache()
    local restr3 = w3:mod("restrictions")
    local npc3 = w3:npc({ id = 10, name = "npc" })
    npc3._restr = { "engine_zone" }
    local st3 = {}
    w3:mod("state").npc_state[10] = st3
    local wanted = { "engine_zone", "zone_a", "zone_a_0001" }
    t.eq(restr3.restrictions_in_place(npc3, st3, wanted), false, "nothing applied yet")
    restr3.apply_npc_restrictions(npc3, st3, wanted)
    t.eq(restr3.restrictions_in_place(npc3, st3, wanted), true, "in place right after applying")
    t.eq(restr3.restrictions_in_place(npc3, st3, { "zone_a" }), false, "a different set is not in place")
    t.eq(w3:count("putting back"), 0, "a changed set is not reported as lifted")

    npc3._restr = { "engine_zone", "zone_a_0001" }
    t.eq(restr3.restrictions_in_place(npc3, st3, wanted), false, "a block lifted by another script is noticed")
    t.eq(w3:count("putting back %[zone_a%]"), 1, "and only that one is named")
    restr3.apply_npc_restrictions(npc3, st3, wanted)
    t.eq(restr3.restrictions_in_place(npc3, st3, wanted), true, "applying again puts it back")
end

local positions = { near = vec(5, 0, 0), far = vec(40, 0, 0) }
t.eq(restr.has_close_new_anomaly({ "near" }, {}, vec(0, 0, 0), 15, positions), true, "a close new zone forces a reroute")
t.eq(restr.has_close_new_anomaly({ "far" }, {}, vec(0, 0, 0), 15, positions), false, "a far new zone does not")
t.eq(restr.has_close_new_anomaly({ "near" }, { near = true }, vec(0, 0, 0), 15, positions), false, "a known zone does not")
t.eq(restr.has_close_new_anomaly({ "gone" }, {}, vec(0, 0, 0), 15, positions), false, "a zone with no position does not")

do
    local w2 = H.new({ settings = { debug_mode = true } })
    w2:mod("core").update_mcm_cache()
    w2:anomaly({ id = 1, name = "zone_near", pos = vec(5, 0, 0) })
    w2:anomaly({ id = 2, name = "zone_free", pos = vec(6, 0, 0) })
    w2:anomaly({ id = 3, name = "zone_far", pos = vec(60, 0, 0) })
    w2:mod("cache").ensure_cache()
    local restr2 = w2:mod("restrictions")
    local stuck = w2:npc({ id = 10, name = "stuck", pos = vec(0, 0, 0) })
    stuck._restr = { "zone_near", "zone_far", "camp_border" }
    restr2.release_engine_restrictions(stuck, 30)
    t.eq(stuck:in_restrictions(), "zone_far,camp_border", "only nearby anomalies are unblocked")
    t.eq(w2:count("stuck server remove_in_restriction%(1%)"), 1, "and dropped from the server object too")
    t.eq(w2:count("server remove_in_restriction"), 1, "a zone that isn't blocked is left alone")
    t.eq(w2:count("unblocked for the sprint: %[zone_near%]"), 1, "the log names them")

    w2:clear_log()
    restr2.release_engine_restrictions(stuck, 30)
    t.eq(w2:count("remove_"), 0, "nothing left to unblock makes no engine call")

    stuck._restr = { "zone_near" }
    w2.server[1] = { name = function() return "something_else" end }
    restr2.release_engine_restrictions(stuck, 30)
    t.eq(stuck:in_restrictions(), "zone_near", "an id that now belongs to something else is not touched")
    w2.server[10] = nil
    restr2.release_engine_restrictions(stuck, 30)
    t.eq(stuck:in_restrictions(), "zone_near", "an NPC with no server object is not touched")
end

t.done()
