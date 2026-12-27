local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("spawn_guard")
local vec = H.vec

local function setup(positions, settings)
    local s = { debug_mode = true }
    for k, v in pairs(settings or {}) do s[k] = v end
    local w = H.new({ settings = s })
    local levels = { [1] = 7, [2] = 8 }
    w.G.clsid = { zone_campfire = 218 }
    w.G.alife = function() return { actor = function() return { m_game_vertex_id = 1 } end } end
    w.G.game_graph = function()
        return { vertex = function(_, id) return { level_id = function() return levels[id] end } end }
    end
    local function server(id, class, pos, vertex)
        w.server[id] = { clsid = function() return class end, position = pos, m_game_vertex_id = vertex }
    end
    server(5, 218, vec(0, 0, 0), 1)
    server(6, 218, vec(100, 0, 0), 2)
    server(7, 1, vec(50, 0, 0), 1)

    local calls = {}
    w.G.drx_da_main = {
        anomaly_radii = { zone_mine_electric_weak = { min = 2, max = 3 }, zone_mine_ghost = { min = 2, max = 3 },
            zone_field_radioactive = { min = 5, max = 8 } },
        drx_da_generate_position = function(smart, section, data)
            calls[#calls + 1] = { smart, section }
            local pos = positions[math.min(#calls, #positions)]
            if data and pos then
                data.seen_root = data.root
                data:insertAndRebuild({ x = pos.x, y = pos.y, z = pos.z })
            end
            return pos or nil
        end,
    }
    w:mod("core").update_mcm_cache()
    w:mod("spawn_guard").on_game_start()
    return w, w.G.drx_da_main.drx_da_generate_position, calls
end

do
    local w, generate, calls = setup({ vec(2, 0, 0), vec(7.5, 0, 0), vec(9, 0, 0) })
    t.eq(generate("smart", "zone_mine_electric_weak").x, 9, "a still anomaly keeps 5 m from its edge to the fire")
    t.eq(#calls, 3, "by trying again")
    t.eq(calls[3][1], "smart", "at the same camp")
end

do
    local w, generate = setup({ vec(9, 0, 0), vec(14, 0, 0), vec(16, 0, 0) })
    t.eq(generate("smart", "zone_mine_ghost").x, 16, "one that travels keeps 15 m")
    w, generate = setup({ vec(12, 0, 0), vec(14, 0, 0) })
    t.eq(generate("smart", "zone_field_radioactive").x, 14, "a wide one keeps further away")
    w, generate = setup({ vec(7, 0, 0), vec(8.5, 0, 0) })
    t.eq(generate("smart", "zone_mine_unknown").x, 8.5, "an unknown one is taken to be 3 m wide")
    w, generate = setup({ vec(100, 0, 0) })
    t.eq(generate("smart", "zone_mine_ghost").x, 100, "campfires on other levels don't count")
    w, generate = setup({ vec(50, 0, 0) })
    t.eq(generate("smart", "zone_mine_ghost").x, 50, "nor do other objects")
end

do
    local w, generate, calls = setup({ vec(3, 0, 0) })
    t.eq(generate("smart", "zone_mine_ghost"), nil, "a camp with no room gets none")
    t.eq(#calls, 12, "after a limited number of tries")
    t.eq(w:count("no spot for %[zone_mine_ghost%] at %[smart%]"), 1, "and the log says so")
end

do
    local inserted = {}
    local data = { root = "root", nearest = function() end,
        insertAndRebuild = function(_, p) inserted[#inserted + 1] = p.x end }
    local w, generate = setup({ vec(2, 0, 0), vec(20, 0, 0) })
    generate("smart", "zone_mine_ghost", data)
    t.ok(#inserted == 1 and inserted[1] == 20, "a rejected spot isn't held against the next anomaly")
end

do
    local w, generate, calls = setup({ vec(2, 0, 0) })
    t.eq(generate("smart").x, 2, "artefacts are left alone")
    w, generate, calls = setup({ vec(2, 0, 0) }, { keep_camps_clear = false })
    t.eq(generate("smart", "zone_mine_ghost").x, 2, "the setting turns it off")
    w, generate, calls = setup({ vec(2, 0, 0) }, { mod_enabled = false })
    t.eq(generate("smart", "zone_mine_ghost").x, 2, "so does the mod being off")
    w, generate, calls = setup({ false })
    t.eq(generate("smart", "zone_mine_ghost"), nil, "a spawner that finds nothing still finds nothing")
    t.eq(#calls, 1, "without extra tries")
end

do
    local w = H.new({ settings = {} })
    w:mod("spawn_guard").on_game_start()
    t.eq(w.G.drx_da_main, nil, "an install without Dynamic Anomalies is left alone")
    w = H.new({ settings = {} })
    w.G.drx_da_main = {}
    w:mod("spawn_guard").on_game_start()
    t.eq(w.G.drx_da_main.drx_da_generate_position, nil, "so is a version without the function")
end

t.done()
