local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("core")

local w = H.new()
local core = w:mod("core")

t.eq(core.safe_call(function(a, b) return a + b end, 2, 3), 5, "safe_call returns the result")
t.eq(core.safe_call(function() error("boom") end), nil, "safe_call returns nil on error")
t.eq(w:count("PCALL_FAIL"), 1, "first failure is logged")
for _ = 1, 3 do core.safe_call(function() error("boom") end) end
t.eq(w:count("PCALL_FAIL"), 2, "a repeat from one call site is logged once")
core.reset_pcall_failures()

t.eq(core.is_valid_object(nil), false, "nil is not a valid object")
t.eq(core.is_valid_object({ id = function() return 65535 end }), false, "id 65535 is not valid")
t.eq(core.is_valid_object({ id = function() return 7 end }), true, "object with an id is valid")

local actor = w:actor()
local alive = w:npc({ id = 10 })
local dead = w:npc({ id = 11, alive = false })
local mutant = w:npc({ id = 12 })
mutant._stalker = false
t.eq(core.is_valid_stalker(alive), true, "live stalker is valid")
t.eq(core.is_valid_stalker(dead), false, "dead stalker is not valid")
t.eq(core.is_valid_stalker(mutant), false, "non-stalker is not valid")
t.eq(core.is_valid_stalker(actor), false, "actor is not a valid stalker")

alive._pos = H.vec(1, 2, 3)
local copy = core.get_position_copy(alive)
t.ok(not rawequal(copy, alive._pos) and copy.x == 1 and copy.y == 2 and copy.z == 3, "position is copied")
t.eq(core.get_position_copy(nil), nil, "no position for nil")

t.eq(core.get_mcm_setting("missing", 42), 42, "default when the option is unset")
w.settings.some_flag = false
t.eq(core.get_mcm_setting("some_flag", true), false, "a stored false is not replaced by the default")

t.eq(core.is_mod_enabled(), true, "enabled before the first read")
t.eq(core.is_debug_enabled(), false, "debug off before the first read")
w.settings.mod_enabled = false
w.settings.debug_mode = true
w.settings.verbose_debug = true
w.settings.show_debug_anomalies = true
core.update_mcm_cache()
t.eq(core.is_mod_enabled(), false, "mod_enabled is cached")
t.eq(core.is_debug_enabled(), true, "debug_mode is cached")
t.eq(core.is_verbose_debug(), true, "verbose_debug is cached")
t.eq(core.should_show_debug_anomalies(), true, "show_debug_anomalies is cached")

w:clear_log()
core.dbg_log("TAG", "value %d", 5)
core.dbg_verbose("TAG", "detail %.1f", 1.25)
core.diag_log("TAG", "always")
t.eq(w.log[1], "[100000][NDA][TAG] value 5", "dbg_log formats and stamps the line")
t.eq(#w.log, 3, "all three log levels print when enabled")

w.settings.debug_mode = false
w.settings.verbose_debug = false
core.update_mcm_cache()
w:clear_log()
core.dbg_log("TAG", "x")
core.dbg_verbose("TAG", "x")
core.diag_log("TAG", "x")
t.eq(#w.log, 1, "only diag_log prints with debug off")

t.ok(not core.surge_started(), "no emission by default")
w.surge = true
t.ok(core.surge_started(), "emission is detected")
t.eq(core.surge_paused(), true, "paused during an emission by default")
w.settings.active_during_surge = true
t.eq(core.surge_paused(), false, "not paused when the option is on")
w.surge = false
w.psi_storm = true
w.settings.active_during_surge = false
t.eq(core.surge_paused(), true, "a psi storm pauses too")
w.psi_storm = false
t.eq(core.surge_paused(), false, "not paused with no event")

t.done()
