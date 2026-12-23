local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("state")

local w = H.new()
local state = w:mod("state")

local held = state.npc_state
held[5] = { push_through = true }
held[9] = {}
state.reset()
t.eq(next(held), nil, "reset empties the table")
t.ok(state.npc_state == held, "reset keeps the same table, so other scripts still see it")

t.done()
