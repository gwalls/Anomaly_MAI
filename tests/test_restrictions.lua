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

local positions = { near = vec(5, 0, 0), far = vec(40, 0, 0) }
t.eq(restr.has_close_new_anomaly({ "near" }, {}, vec(0, 0, 0), 15, positions), true, "a close new zone forces a reroute")
t.eq(restr.has_close_new_anomaly({ "far" }, {}, vec(0, 0, 0), 15, positions), false, "a far new zone does not")
t.eq(restr.has_close_new_anomaly({ "near" }, { near = true }, vec(0, 0, 0), 15, positions), false, "a known zone does not")
t.eq(restr.has_close_new_anomaly({ "gone" }, {}, vec(0, 0, 0), 15, positions), false, "a zone with no position does not")

t.done()
