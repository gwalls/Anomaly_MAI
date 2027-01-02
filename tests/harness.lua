
local H = { passed = 0, failed = 0 }

local sformat = string.format

local here = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
H.scripts_dir = here .. "/../gamedata/scripts"

local function read_file(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end


local Vec = {}
Vec.__index = Vec
Vec.__eq = function() error("No such operator [__eq] defined in class [vector]", 2) end

function Vec:set(x, y, z)
    if type(x) == "table" then
        self.x, self.y, self.z = x.x, x.y, x.z
    else
        self.x, self.y, self.z = x, y, z
    end
    return self
end

function Vec:distance_to(o)
    local dx, dy, dz = self.x - o.x, self.y - o.y, self.z - o.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function H.vec(x, y, z)
    return setmetatable({ x = x or 0, y = y or 0, z = z or 0 }, Vec)
end

local MOVE = { stand = 0, walk = 1, run = 2, standing = 3, crouch = 4 }
local ANIM = { danger = 0, free = 1, panic = 2 }
H.move = MOVE
H.anim = ANIM

local IDS = {
    action_alife_planner = 2, action_combat_planner = 3, action_danger_planner = 4,
    action_gather_items = 5, action_death_planner = 6, action_anomaly_planner = 7,
    detect_anomaly = 11, get_out_of_anomaly = 12, action_script = 92, property_anomaly = 40, property_alive = 41,
    property_enemy = 42, property_danger = 43, sound_injuring = 2,
}
H.ids = IDS


local World = {}
World.__index = World

local function split_names(s)
    local out = {}
    for name in tostring(s or ""):gmatch("[^,]+") do out[#out + 1] = name end
    return out
end

function World:record(fmt, ...)
    self.log[#self.log + 1] = "CALL " .. sformat(fmt, ...)
end

function World:load(name, src)
    local ns = setmetatable({}, { __index = self.G })
    rawset(self.G, name, ns)
    local chunk, err = loadstring(src, "@" .. name .. ".script")
    assert(chunk, err)
    setfenv(chunk, ns)
    chunk()
    return ns
end

function World:mod(short)
    return self.G[self.prefix .. short]
end

function World:fire(name, ...)
    local list = self.callbacks[name]
    if not list then return end
    for i = 1, #list do list[i](...) end
end

function World:advance(ms)
    local target = self.now + ms
    while true do
        local due = nil
        for _, ev in pairs(self.events) do
            if ev.time <= target and (not due or ev.time < due.time
                    or (ev.time == due.time and ev.seq < due.seq)) then
                due = ev
            end
        end
        if not due then break end
        if due.time > self.now then self.now = due.time end
        local fired_at = due.time
        local finished = due.fn(unpack(due.args))
        if self.events[due.key] == due then
            if finished == true then
                self.events[due.key] = nil
            elseif due.time == fired_at then
                due.time = fired_at + 16
            end
        end
    end
    self.now = target
end

function World:lines(pattern)
    local out = {}
    for i = 1, #self.log do
        if self.log[i]:find(pattern) then out[#out + 1] = self.log[i] end
    end
    return out
end

function World:count(pattern)
    return #self:lines(pattern)
end

function World:clear_log()
    self.log = {}
end

local Npc = {}
Npc.__index = Npc

function Npc:id() return self._id end
function Npc:name() return self._name end
function Npc:section() return self._section end
function Npc:profile_name() return self._profile end
function Npc:position() return self._pos end
function Npc:alive() return self._alive end
function Npc:character_community() return self._community end
function Npc:best_enemy() return self._enemy end
function Npc:movement_type() return self._move end
function Npc:target_movement_type() return self._target_move or self._move end
function Npc:path_completed() return self._path_done == true end
function Npc:has_info(info) return self._info[info] == true end
function Npc:in_restrictions() return table.concat(self._restr, ",") end
function Npc:accessible() return self._accessible ~= false end
function Npc:inside_anomaly() return self._inside == true end
function Npc:item_in_slot(slot) return self._worn and self._worn[slot] end
function Npc:play_sound(sound) self._sounds = self._sounds or {}; table.insert(self._sounds, sound) end
function Npc:get_visual_name() return self._visual or "actors\\stalker_test\\stalker_test" end
function Npc:level_vertex_id() return self._vertex or 1 end
function Npc:direction() return self._dir or H.vec(1, 0, 0) end
function Npc:mental_state() return self._mental or 0 end
function Npc:set_mental_state(m) self._mental = m end
function Npc:set_body_state(b) self._body = b end
function Npc:set_desired_position() end
function Npc:set_desired_direction() end
function Npc:clear_animations() end
function Npc:is_body_turning() return self._turning == true end
function Npc:path_type() return self._path_type or 0 end
function Npc:set_path_type(v) self._path_type = v end
function Npc:set_dest_level_vertex_id(vid) self._dest = vid end

function Npc:add_restrictions(out, inn)
    self._w:record("%s add_restrictions(%s)", self._name, tostring(inn))
    for _, name in ipairs(split_names(inn)) do self._restr[#self._restr + 1] = name end
end

function Npc:remove_restrictions(out, inn)
    self._w:record("%s remove_restrictions(%s)", self._name, tostring(inn))
    local drop = {}
    for _, name in ipairs(split_names(inn)) do drop[name] = true end
    local kept = {}
    for _, name in ipairs(self._restr) do
        if not drop[name] then kept[#kept + 1] = name end
    end
    self._restr = kept
end

function Npc:invalidate_restrictions()
    self._w:record("%s invalidate_restrictions()", self._name)
end

function Npc:set_enable_anomalies_pathfinding(on)
    self._w:record("%s set_enable_anomalies_pathfinding(%s)", self._name, tostring(on))
    self._feel = on
end

function Npc:set_enable_anomalies_damage(on)
    if self._damage ~= on then
        self._w:record("%s set_enable_anomalies_damage(%s)", self._name, tostring(on))
    end
    self._damage = on
end

function Npc:set_movement_type(m)
    self._w:record("%s set_movement_type(%s)", self._name, tostring(m))
    self._move = m
end

function Npc:movement_enabled(v)
    if v ~= nil then self._w:record("%s movement_enabled(%s)", self._name, tostring(v)) end
    return true
end

function Npc:motivation_action_manager()
    local npc = self
    return {
        initialized = function() return true end,
        current_action_id = function() return npc._action or IDS.action_alife_planner end,
        action = function()
            return {
                initialized = function() return true end,
                current_action_id = function() return npc._sub_action or 0 end,
            }
        end,
    }
end

function World:npc(o)
    local n = setmetatable({
        _w = self, _stalker = true, _id = o.id, _name = o.name or ("npc_" .. o.id),
        _section = o.section or "sim_default_stalker_0", _profile = o.profile or "sim_default_stalker_0",
        _pos = o.pos or H.vec(), _alive = o.alive ~= false, _community = o.community or "stalker",
        _rank = o.rank or "novice", _move = o.move or MOVE.walk, _enemy = o.enemy,
        _restr = {}, _info = {}, health = o.health or 1.0,
    }, Npc)
    if o.info then
        for _, info in ipairs(o.info) do n._info[info] = true end
    end
    self.objects[o.id] = n
    self.server[o.id] = self.server[o.id] or { name = function() return n._name end }
    self.G.db.OnlineStalkers[o.id] = n
    if o.scheme then self.G.db.storage[o.id] = { active_scheme = o.scheme } end
    return n
end

function World:squad(name, members)
    local w = self
    local fields = { rush_to_target = false }
    local squad = setmetatable({}, {
        __index = function(_, k)
            if k == "squad_members" then
                return function()
                    local i = 0
                    return function()
                        i = i + 1
                        local m = members[i]
                        return m and { id = m._id } or nil
                    end
                end
            end
            return fields[k]
        end,
        __newindex = function(_, k, v)
            if fields[k] ~= v then w:record("squad %s %s=%s", name, k, tostring(v)) end
            fields[k] = v
        end,
    })
    for _, m in ipairs(members) do m._squad = squad end
    return squad
end

local Zone = {}
Zone.__index = Zone

function Zone:id() return self._id end
function Zone:name() return self._name end
function Zone:section() return self._section end
function Zone:position() return self._pos end
function Zone:is_enabled_anomaly() return self._enabled end
function Zone:get_restrictor_type() return self._rtype end
function Zone:is_anomaly() return true end

function Zone:force_set_restrictor_type(t)
    self._w:record("%s force_set_restrictor_type(%s)", self._name, tostring(t))
    self._rtype = t
end

function Zone:inside(pos, margin)
    return pos:distance_to(self._pos) <= self._radius + (margin or 0)
end

function World:anomaly(o)
    local z = setmetatable({
        _w = self, _id = o.id, _name = o.name, _section = o.section or "zone_mine_gravitational_weak",
        _pos = o.pos or H.vec(), _radius = o.radius or 3, _rtype = o.rtype or 0,
        _enabled = o.enabled ~= false,
    }, Zone)
    self.objects[o.id] = z
    self.server[o.id] = {
        name = function() return z._name end,
        section_name = function() return z._section end,
    }
    local fields = self.G.bind_anomaly_field.fields_by_names
    fields[#fields + 1] = { object = z }
    return z
end

function H.new(opts)
    opts = opts or {}
    local w = setmetatable({
        now = opts.now or 100000, log = {}, settings = opts.settings or {},
        objects = {}, server = {}, story = {}, params = {}, spots = {},
        callbacks = {}, events = {}, event_seq = 0, missing = {},
        level_name = opts.level or "l01_escape", surge = false, psi_storm = false,
        prefix = opts.prefix or "zz_nda_", scripts = opts.scripts or H.scripts_dir,
    }, World)

    local G = {}
    w.G = G
    G._G = G

    G.printf = function(fmt, ...)
        local args, i = { ... }, 0
        local line = tostring(fmt):gsub("%%s", function()
            i = i + 1
            return tostring(args[i])
        end)
        w.log[#w.log + 1] = line
    end
    G.time_global = function() return w.now end
    G.vector = function() return H.vec() end
    G.move = MOVE
    G.anim = ANIM
    G.stalker_ids = IDS
    G.cast_planner = function(a) return a end
    G.world_property = function(id, value) return { id = id, value = value } end

    G.level = {
        name = function() return w.level_name end,
        object_by_id = function(id) return w.objects[id] end,
        map_has_object_spot = function(id, kind) return w.spots[id .. ":" .. kind] and 1 or 0 end,
        map_add_object_spot_ser = function(id, kind, hint)
            w:record("map_add_object_spot_ser(%s, %s, %s)", tostring(id), kind, tostring(hint))
            w.spots[id .. ":" .. kind] = true
        end,
        map_add_object_spot = function(id, kind, hint)
            w:record("map_add_object_spot(%s, %s, %s)", tostring(id), kind, tostring(hint))
            w.spots[id .. ":" .. kind] = true
        end,
        map_remove_object_spot = function(id, kind)
            w:record("map_remove_object_spot(%s, %s)", tostring(id), kind)
            w.spots[id .. ":" .. kind] = nil
        end,
    }

    w.vertices = { H.vec() }
    G.level.vertex_position = function(vid) return w.vertices[vid] end
    G.level.vertex_in_direction = function(vid, dir, dist)
        local from = w.vertices[vid]
        w.vertices[#w.vertices + 1] = H.vec(from.x + dir.x * dist, from.y, from.z + dir.z * dist)
        return #w.vertices
    end

    G.property_evaluator, G.action_base = {}, {
        initialize = function() end, execute = function() end, finalize = function() end,
    }
    G.property_evaluator_const = function(value) return { const = value } end
    G.super = function() end
    G.class = function(name)
        local cls = {}
        cls.__index = cls
        setmetatable(cls, { __call = function(_, ...)
            local obj = setmetatable({ pre = {}, eff = {} }, cls)
            obj:__init(...)
            return obj
        end })
        function cls:add_precondition(p) self.pre[p.id] = p.value end
        function cls:add_effect(p) self.eff[p.id] = p.value end
        rawset(G, name, cls)
        return function() end
    end
    G.game_object = { level_path = 1 }
    G.state_mgr = { set_state = function(npc, state) npc._state = state end }
    G.state_mgr_weapon = { weapon_locked = function(npc) return npc._weapon_locked == true end }
    G.state_lib = { states = {
        idle = {}, guard = { movement = MOVE.stand }, patrol = { movement = MOVE.walk }, rush = { movement = MOVE.run },
    } }
    G.modules = { stype_stalker = 0 }
    G.schemes = {}
    G.LoadScheme = function(file, scheme) G.schemes[scheme] = file end

    G.db = { actor = nil, OnlineStalkers = {}, storage = {} }
    G.bind_anomaly_field = { fields_by_names = {} }
    G.alife_object = function(id) return w.server[id] end
    G.alife = function()
        return { remove_in_restriction = function(_, se_obj, id)
            w:record("%s server remove_in_restriction(%s)", se_obj:name(), tostring(id))
        end }
    end

    G.IsStalker = function(o) return o ~= nil and o._stalker == true end
    G.IsTrader = function(o) return o ~= nil and o._trader == true end
    G.IsWounded = function(o) return o ~= nil and o._wounded == true end
    G.get_object_story_id = function(id) return w.story[id] end
    G.get_object_squad = function(o) return o and o._squad or nil end
    G.ranks = { get_obj_rank_name = function(o) return o and o._rank or nil end }
    G.SYS_GetParam = function(_, section, key, default)
        local v = w.params[section .. "|" .. key]
        if v == nil then return default end
        return v
    end
    w.outfits, w.sections, w.difficulty = {}, {}, 1
    G.hit = { burn = 0, shock = 1, chemical_burn = 2, radiation = 3, telepatic = 4, strike = 5, light_burn = 11 }
    G.ini_sys = { section_exist = function(_, section) return w.sections[section] ~= false end }
    G.level.get_game_difficulty = function() return w.difficulty end
    G.death_manager = { get_outfit_by_visual = function(visual)
        assert(type(visual) == "string", "get_outfit_by_visual needs a string")
        return w.outfits[visual]
    end }
    G.exec_console_cmd = function(cmd) w:record("exec_console_cmd(%s)", tostring(cmd)) end

    G.surge_manager = {
        is_loaded = function() return true end,
        is_started = function() return w.surge end,
    }
    G.psi_storm_manager = {
        is_loaded = function() return true end,
        is_started = function() return w.psi_storm end,
    }

    G.RegisterScriptCallback = function(name, fn)
        w.callbacks[name] = w.callbacks[name] or {}
        table.insert(w.callbacks[name], fn)
    end
    G.UnregisterScriptCallback = function(name, fn)
        local list = w.callbacks[name]
        if not list then return end
        for i = #list, 1, -1 do
            if list[i] == fn then table.remove(list, i) end
        end
    end

    G.CreateTimeEvent = function(ev, act, delay, fn, ...)
        local key = tostring(ev) .. "/" .. tostring(act)
        if w.events[key] then return end
        w.event_seq = w.event_seq + 1
        w.events[key] = { key = key, time = w.now + delay * 1000, fn = fn, args = { ... }, seq = w.event_seq }
    end
    G.RemoveTimeEvent = function(ev, act)
        w.events[tostring(ev) .. "/" .. tostring(act)] = nil
    end
    G.ResetTimeEvent = function(ev, act, delay)
        local e = w.events[tostring(ev) .. "/" .. tostring(act)]
        if e then e.time = w.now + delay * 1000 end
    end

    rawset(G, w.prefix .. "mcm", { get_config = function(key) return w.settings[key] end })

    setmetatable(G, {
        __index = function(_, k)
            local v = _G[k]
            if v ~= nil then return v end
            if type(k) == "string" and not w.missing[k] then
                local src = read_file(w.scripts .. "/" .. k .. ".script")
                if src then return w:load(k, src) end
                w.missing[k] = true
            end
            return nil
        end,
    })

    return w
end

function World:actor(pos)
    local a = setmetatable({ _w = self, _id = 0, _name = "actor", _pos = pos or H.vec(), _alive = true,
        _restr = {}, _info = {} }, Npc)
    a.give_game_news = function(_, title, text)
        self:record("give_game_news(%s, %s)", tostring(title), tostring(text))
    end
    self.objects[0] = a
    self.G.db.actor = a
    return a
end


function H.suite(name)
    local t = { name = name, failed = 0, passed = 0 }

    local function note(ok, label, detail)
        if ok then
            t.passed = t.passed + 1
            H.passed = H.passed + 1
        else
            t.failed = t.failed + 1
            H.failed = H.failed + 1
            print(sformat("FAIL %s: %s%s", name, label, detail and (" (" .. detail .. ")") or ""))
        end
    end

    function t.ok(cond, label)
        note(cond and true or false, label)
    end

    function t.eq(got, want, label)
        note(rawequal(got, want), label, sformat("got %s, want %s", tostring(got), tostring(want)))
    end

    function t.done()
        print(sformat("%-14s %d passed, %d failed", name, t.passed, t.failed))
        if H.standalone ~= false and t.failed > 0 then os.exit(1) end
    end

    return t
end

return H
