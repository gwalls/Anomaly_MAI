-- Playtest statistics, taken from the game log. Needs Debug Mode on in the mod settings.
--
--   luajit playtests/stats.lua <log> <YYYY-MM-DD> [staged|normal] [note]   record a log
--   luajit playtests/stats.lua                                             rewrite STATS.md
--
-- One session is one game load. Recording a longer copy of the same log replaces its sessions.

local M = {}

local ENCOUNTER_GAP_MS = 10000
local AFTERMATH_MS = 10000
local DEATH_LINK_MS = 60000
local SPRINT_WATCH_MS = 8000
local BIG_LOSS = 0.25
local HURT = 0.02
local MIN_MINUTES = 1
-- Deaths carry the engine's killer from this launch on. Earlier sessions have no usable count.
local DEATHS_LOGGED_FROM = "2026-12-24 09:14"

local SESSION_FIELDS = {
    "session", "setup", "levels", "minutes", "noticed", "noticed_untouched", "caught", "encounters",
    "deaths", "anomaly_deaths", "weakened_deaths", "sprints", "sprints_bad", "contact_sprints",
    "contact_sprints_bad", "runs", "runs_clear", "runs_nowhere", "loot_blocked", "heal_blocked",
    "errors", "crashed", "damage_when_calm", "note", "stalkers_around", "stalkers_seen",
}
local ENCOUNTER_FIELDS = {
    "session", "time", "stalker", "rank", "level", "zone", "kind", "seconds", "hits",
    "hp_start", "hp_low", "combat", "outcome",
}

local KINDS = {
    { "fireball", "fireball" }, { "torrid_zone", "fireball" }, { "ghost", "ghost" }, { "thermal", "thermal" }, { "zharka", "thermal" },
    { "electr", "electric" }, { "acidic", "acid" }, { "chemical", "chemical" },
    { "gravi", "gravity" }, { "springboard", "gravity" }, { "vortex", "gravity" }, { "galantine", "electric" },
}

function M.kind_of(zone)
    for _, k in ipairs(KINDS) do
        if zone:find(k[1], 1, true) then return k[2] end
    end
    return "other"
end

local MOVING = { fireball = true, ghost = true }

local function seconds_of(clock)
    local h, m, s = clock:match("^(%d+):(%d+):([%d.]+)$")
    return h * 3600 + m * 60 + tonumber(s)
end

local function next_day(date)
    local y, m, d = date:match("^(%d+)-(%d+)-(%d+)$")
    return os.date("%Y-%m-%d", os.time({ year = y, month = m, day = d + 1, hour = 12 }))
end

local function count(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

local function new_session(id)
    return {
        id = id, levels = {}, level_seen = {}, noticed = {}, caught = {}, encounters = {}, open = {},
        latest = {}, hp = {}, ranks = {}, sprints = {}, deaths = 0, anomaly_deaths = 0, weakened_deaths = 0,
        runs = 0, runs_clear = 0, runs_nowhere = 0, loot_blocked = 0, heal_blocked = 0,
        errors = 0, crashed = false, calm = false, headcounts = 0, headcount_sum = 0, seen = 0,
    }
end

local function note_health(s, who, now, hp)
    s.hp[who] = hp
    for _, e in ipairs(s.latest[who] or {}) do
        if now - e.last <= AFTERMATH_MS and hp < e.hp_low then e.hp_low = hp end
    end
    for _, r in ipairs(s.sprints) do
        if r.who == who and r.hp and now - r.at <= SPRINT_WATCH_MS and r.hp - hp >= BIG_LOSS then r.bad = true end
    end
end

local function start_encounter(s, who, zone, now, clock, rank, hp)
    local e = {
        who = who, zone = zone, first = now, last = now, clock = clock, rank = rank or s.ranks[who] or "unknown",
        level = s.level, hits = 0, hp_start = hp, hp_low = hp, combat = false,
    }
    s.encounters[#s.encounters + 1] = e
    s.open[who .. "|" .. zone] = e
    s.latest[who] = s.latest[who] or {}
    table.insert(s.latest[who], e)
    return e
end

local function on_damage(s, now, clock, text)
    local who, rank, state, zone, hp, rest =
        text:match("^%[(.-)%] %((%S+) (%S+)%) walked into %[(.-)%] hp=([%d.]+)(.*)")
    if not who then return end
    s.ranks[who] = rank
    local ignored = rest:find("ignored type", 1, true)
    if ignored and not MOVING[M.kind_of(zone)] then return end
    hp = tonumber(hp)
    note_health(s, who, now, hp)
    local e = s.open[who .. "|" .. zone]
    if not e or now - e.last > ENCOUNTER_GAP_MS then e = start_encounter(s, who, zone, now, clock, rank, hp) end
    e.last, e.hits = now, e.hits + 1
    s.caught[who] = true
    if state == "combat" then e.combat = true else s.calm = true end
end

local function on_death(s, now, clock, text)
    local who, killer, anomaly = text:match("^%[(.-)%] killer=%[(.-)%] anomaly=(%a+)")
    if not who then return end
    s.deaths = s.deaths + 1
    for _, r in ipairs(s.sprints) do
        if r.who == who and now - r.at <= SPRINT_WATCH_MS then r.bad = true end
    end
    if anomaly == "true" then
        s.anomaly_deaths = s.anomaly_deaths + 1
        local e = s.open[who .. "|" .. killer]
        if not e or now - e.last > DEATH_LINK_MS then
            e = start_encounter(s, who, killer, now, clock, nil, s.hp[who] or 1)
        end
        e.died, e.hp_low = true, 0
        s.caught[who] = true
    else
        for _, e in ipairs(s.latest[who] or {}) do
            if now - e.last <= DEATH_LINK_MS and e.hp_start - e.hp_low > HURT then
                s.weakened_deaths = s.weakened_deaths + 1
                break
            end
        end
    end
end

local function on_line(s, now, clock, tag, text)
    if tag == "DAMAGE" then
        on_damage(s, now, clock, text)
    elseif tag == "DEATH" then
        on_death(s, now, clock, text)
    elseif tag == "CONTACT" then
        local who, hp = text:match("^%[(.-)%] .-hp=([%d.]+)")
        if who then note_health(s, who, now, tonumber(hp)) end
    elseif tag == "DETECT" then
        local who = text:match("^%[(.-)%] .-detected")
        if who then s.noticed[who] = true end
    elseif tag == "PUSH_THROUGH" then
        local who, reason = text:match("^%[(.-)%] sprinting through %((.-),")
        if who then
            s.sprints[#s.sprints + 1] = {
                who = who, at = now, hp = s.hp[who], contact = reason == "in contact" or reason == "parked in zone",
            }
        end
    elseif tag == "FLEE" then
        if text:find("] running from", 1, true) then s.runs = s.runs + 1 end
        if text:find("(clear)", 1, true) then s.runs_clear = s.runs_clear + 1 end
        if text:find("(nowhere to run)", 1, true) then s.runs_nowhere = s.runs_nowhere + 1 end
    elseif tag == "LOOT_GUARD" then
        if text:find("blocked corpse", 1, true) then s.loot_blocked = s.loot_blocked + 1 end
    elseif tag == "HEAL_GUARD" then
        if text:find("] blocked", 1, true) or text:find("] skipped", 1, true) then
            s.heal_blocked = s.heal_blocked + 1
        end
    elseif tag == "POPULATION" then
        local around, seen = text:match("^stalkers=(%d+) seen=(%d+)")
        if around then
            s.headcounts = s.headcounts + 1
            s.headcount_sum = s.headcount_sum + tonumber(around)
            s.seen = math.max(s.seen, tonumber(seen))
        end
    elseif tag == "CACHE" then
        local level = text:match("anomalies on (%S+)")
        if level then
            s.level = level
            if not s.level_seen[level] then
                s.level_seen[level] = true
                s.levels[#s.levels + 1] = level
            end
        end
    end
end

function M.parse(lines, date)
    local sessions, s, last_seconds = {}, nil, nil
    for line in lines do
        line = line:gsub("\r$", "")
        local clock = line:match("^%*? ?%[(%d+:%d+:[%d.]+)%]")
        if clock then
            local sec = seconds_of(clock)
            if last_seconds and sec < last_seconds - 43200 then date = next_day(date) end
            last_seconds = sec
        end
        if line:find("loading script _G.script", 1, true) and clock then
            s = new_session(date .. " " .. clock:sub(1, 8))
            sessions[#sessions + 1] = s
        elseif s then
            if line:find("[NDA]", 1, true) and line:find("_FAIL]", 1, true) then s.errors = s.errors + 1 end
            if line:find("stack trace:", 1, true) then s.crashed = true end
            local now, tag, text = line:match("^%[[%d:.]+%] %[(%d+)%]%[NDA%]%[([%u_]+)%] (.*)")
            if now then
                now = tonumber(now)
                s.first, s.last = s.first or now, now
                on_line(s, now, clock, tag, text)
            end
        end
    end
    return sessions
end

local function num(v, places)
    return string.format("%." .. places .. "f", v)
end

function M.rows(s, setup, note)
    local minutes = s.first and (s.last - s.first) / 60000 or 0
    local untouched, bad, contact, contact_bad = 0, 0, 0, 0
    for who in pairs(s.noticed) do
        if not s.caught[who] then untouched = untouched + 1 end
    end
    for _, r in ipairs(s.sprints) do
        if r.bad then bad = bad + 1 end
        if r.contact then
            contact = contact + 1
            if r.bad then contact_bad = contact_bad + 1 end
        end
    end
    local known = s.id >= DEATHS_LOGGED_FROM
    local row = {
        session = s.id, setup = setup or "", levels = table.concat(s.levels, " "), minutes = num(minutes, 1),
        noticed = count(s.noticed), noticed_untouched = untouched, caught = count(s.caught),
        encounters = #s.encounters, deaths = known and s.deaths or "", anomaly_deaths = known and s.anomaly_deaths or "",
        weakened_deaths = known and s.weakened_deaths or "", sprints = #s.sprints, sprints_bad = bad,
        contact_sprints = contact, contact_sprints_bad = contact_bad, runs = s.runs, runs_clear = s.runs_clear,
        runs_nowhere = s.runs_nowhere, loot_blocked = s.loot_blocked, heal_blocked = s.heal_blocked,
        errors = s.errors, crashed = s.crashed and "yes" or "no", damage_when_calm = s.calm and "yes" or "",
        note = note or "",
        stalkers_around = s.headcounts > 0 and num(s.headcount_sum / s.headcounts, 1) or "",
        stalkers_seen = s.headcounts > 0 and s.seen or "",
    }
    local encounters = {}
    for _, e in ipairs(s.encounters) do
        local outcome = e.died and "died" or e.hp_start - e.hp_low > HURT and "hurt" or "unhurt"
        encounters[#encounters + 1] = {
            session = s.id, time = e.clock:sub(1, 8), stalker = e.who, rank = e.rank, level = e.level or s.levels[1] or "unknown",
            zone = e.zone, kind = M.kind_of(e.zone), seconds = num((e.last - e.first) / 1000, 1), hits = e.hits,
            hp_start = num(e.hp_start, 2), hp_low = num(e.hp_low, 2), combat = e.combat and "yes" or "no",
            outcome = outcome,
        }
    end
    return row, encounters
end

function M.to_csv(fields, rows)
    local out = { table.concat(fields, ",") }
    for _, r in ipairs(rows) do
        local cells = {}
        for i, f in ipairs(fields) do
            local v = tostring(r[f] == nil and "" or r[f])
            cells[i] = v:find('[,"]') and '"' .. v:gsub('"', '""') .. '"' or v
        end
        out[#out + 1] = table.concat(cells, ",")
    end
    return table.concat(out, "\n") .. "\n"
end

local function cells_of(line)
    local cells, at = {}, 1
    while at <= #line + 1 do
        if line:sub(at, at) == '"' then
            local stop = at
            repeat
                stop = line:find('"', stop + 1, true)
                local doubled = line:sub(stop + 1, stop + 1) == '"'
                if doubled then stop = stop + 1 end
            until not doubled
            cells[#cells + 1] = (line:sub(at + 1, stop - 1):gsub('""', '"'))
            at = stop + 2
        else
            local comma = line:find(",", at, true) or #line + 1
            cells[#cells + 1] = line:sub(at, comma - 1)
            at = comma + 1
        end
    end
    return cells
end

function M.from_csv(text)
    local rows, fields = {}, nil
    for line in text:gmatch("[^\r\n]+") do
        local cells = cells_of(line)
        if not fields then
            fields = cells
        else
            local row = {}
            for i, f in ipairs(fields) do row[f] = cells[i] or "" end
            rows[#rows + 1] = row
        end
    end
    return rows
end

-- Adds the parsed sessions to the stored rows. A session already stored is replaced only by a
-- longer reading of it, and keeps its setup and note unless new ones are given.
function M.merge(sessions, encounters, parsed, setup, note)
    local stored = {}
    for i, r in ipairs(sessions) do stored[r.session] = i end
    local added = 0
    for _, s in ipairs(parsed) do
        local row, found = M.rows(s, setup, note)
        local i = stored[row.session]
        local old = i and sessions[i]
        if tonumber(row.minutes) >= MIN_MINUTES and (not old or tonumber(row.minutes) >= tonumber(old.minutes)) then
            if old then
                if not setup then row.setup = old.setup end
                if not note then row.note = old.note end
                sessions[i] = row
                for k = #encounters, 1, -1 do
                    if encounters[k].session == row.session then table.remove(encounters, k) end
                end
            else
                sessions[#sessions + 1] = row
            end
            for _, e in ipairs(found) do encounters[#encounters + 1] = e end
            added = added + 1
        end
    end
    table.sort(sessions, function(a, b) return a.session < b.session end)
    local order = {}
    for i, e in ipairs(encounters) do order[e] = i end
    table.sort(encounters, function(a, b)
        if a.session ~= b.session then return a.session < b.session end
        return order[a] < order[b]
    end)
    return added
end

local function percent(part, whole)
    if whole == 0 then return "-" end
    return string.format("%.0f%% (%d of %d)", 100 * part / whole, part, whole)
end

local function per_hour(n, minutes)
    if minutes == 0 then return "-" end
    return string.format("%.1f", n * 60 / minutes)
end

local function total(rows)
    local t = { sessions = #rows, known_minutes = 0, counted_minutes = 0, stalker_minutes = 0, counted_deaths = 0 }
    for _, f in ipairs(SESSION_FIELDS) do t[f] = 0 end
    for _, r in ipairs(rows) do
        for _, f in ipairs(SESSION_FIELDS) do t[f] = t[f] + (tonumber(r[f]) or 0) end
        if r.deaths ~= "" then t.known_minutes = t.known_minutes + tonumber(r.minutes) end
        local around = tonumber(r.stalkers_around)
        if around then
            t.counted_minutes = t.counted_minutes + tonumber(r.minutes)
            t.stalker_minutes = t.stalker_minutes + around * tonumber(r.minutes)
            t.counted_deaths = t.counted_deaths + tonumber(r.anomaly_deaths)
        end
    end
    return t
end

local function table_of(out, head, rows)
    out[#out + 1] = "| " .. table.concat(head, " | ") .. " |"
    out[#out + 1] = "|" .. string.rep("---|", #head)
    for _, r in ipairs(rows) do out[#out + 1] = "| " .. table.concat(r, " | ") .. " |" end
    out[#out + 1] = ""
end

local LEVEL_NAMES = {
    l06_rostok = "Wild Territory", l05_bar = "Bar", l01_escape = "Cordon", l02_garbage = "Garbage",
    l04_darkvalley = "Dark Valley", l08_yantar = "Yantar", y04_pole = "Clear Sky Pole", k00_marsh = "Great Swamps",
    k01_darkscape = "Darkscape", l03_agroprom = "Agroprom",
}

local function level_names(levels)
    return (levels:gsub("%S+", function(l) return LEVEL_NAMES[l] or l end))
end

local function days(sessions, encounters)
    local by_day, names = {}, {}
    for _, r in ipairs(sessions) do
        local day = r.session:sub(1, 10)
        if not by_day[day] then
            by_day[day] = { sessions = {}, met = 0, died = 0, hurt = 0 }
            names[#names + 1] = day
        end
        table.insert(by_day[day].sessions, r)
    end
    for _, e in ipairs(encounters) do
        local d = by_day[e.session:sub(1, 10)]
        d.met = d.met + 1
        if e.outcome ~= "unhurt" then d.hurt = d.hurt + 1 end
        if e.outcome == "died" then d.died = d.died + 1 end
    end
    table.sort(names, function(a, b) return a > b end)
    local rows = {}
    for _, day in ipairs(names) do
        local d = by_day[day]
        local t = total(d.sessions)
        local logged = t.known_minutes > 0
        rows[#rows + 1] = {
            day, num(t.minutes / 60, 1), per_hour(d.met, t.minutes), percent(d.hurt, d.met),
            logged and t.anomaly_deaths or "not logged", per_hour(t.anomaly_deaths, t.known_minutes),
            percent(t.anomaly_deaths, t.deaths), percent(t.contact_sprints_bad, t.contact_sprints),
        }
    end
    return rows
end

local function breakdown(encounters, field, order)
    local groups, names = {}, {}
    for _, e in ipairs(encounters) do
        local g = groups[e[field]]
        if not g then
            g = { n = 0, unhurt = 0, hurt = 0, died = 0 }
            groups[e[field]] = g
            names[#names + 1] = e[field]
        end
        g.n = g.n + 1
        g[e.outcome] = g[e.outcome] + 1
    end
    table.sort(names, function(a, b)
        if order then return (order[a] or 99) < (order[b] or 99) end
        if groups[a].n ~= groups[b].n then return groups[a].n > groups[b].n end
        return a < b
    end)
    local rows = {}
    for _, name in ipairs(names) do
        local g = groups[name]
        rows[#rows + 1] = { name, g.n, percent(g.unhurt, g.n), percent(g.hurt, g.n), percent(g.died, g.n) }
    end
    return rows
end

local RANKS = { novice = 1, trainee = 2, experienced = 3, professional = 4, veteran = 5, expert = 6, master = 7, legend = 8 }

function M.report(sessions, encounters)
    local out = {
        "# Playtest statistics", "",
        "Written by `stats.lua` from `sessions.csv` and `encounters.csv`. Don't edit it by hand.", "",
        "An **encounter** is one stalker being caught by one anomaly, until 10 seconds pass without contact. "
            .. "Campfires, burning fuzz and other ignored types are left out. Play time excludes pauses.", "",
        "**Staged** sessions are ones where stalkers were spawned next to anomalies on purpose, so their "
            .. "death rates run high. **Unmarked** sessions may include some of that too.", "",
        "**Stalkers seen** counts everyone who came near the player, once per load. Older "
            .. "builds didn't log it, and the figures that use it leave those sessions out.", "",
    }
    local groups = { all = sessions, normal = {}, staged = {}, unmarked = {} }
    for _, r in ipairs(sessions) do
        table.insert(groups[r.setup ~= "" and r.setup or "unmarked"], r)
    end
    local columns, head = {}, { "" }
    for _, name in ipairs({ "all", "normal", "staged", "unmarked" }) do
        if #groups[name] > 0 then
            columns[#columns + 1] = total(groups[name])
            head[#head + 1] = name:sub(1, 1):upper() .. name:sub(2)
        end
    end
    local function line(label, f)
        local r = { label }
        for _, t in ipairs(columns) do r[#r + 1] = f(t) end
        return r
    end
    out[#out + 1] = "## Overall"
    out[#out + 1] = ""
    table_of(out, head, {
        line("Sessions", function(t) return t.sessions end),
        line("Hours played", function(t) return num(t.minutes / 60, 1) end),
        line("Hours with deaths logged", function(t) return num(t.known_minutes / 60, 1) end),
        line("Anomaly deaths per hour", function(t) return per_hour(t.anomaly_deaths, t.known_minutes) end),
        line("Share of all stalker deaths caused by anomalies", function(t) return percent(t.anomaly_deaths, t.deaths) end),
        line("Stalkers around on average", function(t)
            return t.counted_minutes > 0 and num(t.stalker_minutes / t.counted_minutes, 1) or "-"
        end),
        line("Stalkers seen who were killed by an anomaly", function(t) return percent(t.counted_deaths, t.stalkers_seen) end),
        line("Anomaly deaths per 100 stalker-hours", function(t) return per_hour(t.counted_deaths * 100, t.stalker_minutes) end),
        line("Killed by something else within a minute of being hurt by an anomaly", function(t) return t.weakened_deaths end),
        line("Encounters per hour", function(t) return per_hour(t.encounters, t.minutes) end),
        line("Stalkers who noticed an anomaly and never touched one", function(t) return percent(t.noticed_untouched, t.noticed) end),
        line("Sprints followed by heavy damage or death", function(t) return percent(t.sprints_bad, t.sprints) end),
        line("The same, for sprints started inside an anomaly", function(t) return percent(t.contact_sprints_bad, t.contact_sprints) end),
        line("Runs from a moving anomaly that got clear", function(t) return percent(t.runs_clear, t.runs) end),
        line("Runs with nowhere to go", function(t) return percent(t.runs_nowhere, t.runs) end),
        line("Looting trips into anomalies stopped", function(t) return t.loot_blocked end),
        line("NDA errors", function(t) return t.errors end),
    })

    out[#out + 1] = "## By day"
    out[#out + 1] = ""
    table_of(out, { "Day", "Hours", "Encounters per hour", "Encounters that hurt or killed", "Anomaly deaths",
        "Anomaly deaths per hour", "Share of all deaths", "Sprints inside an anomaly that went badly" },
        days(sessions, encounters))

    local known = {}
    for _, r in ipairs(sessions) do known[r.session] = r.deaths ~= "" end
    local counted = {}
    for _, e in ipairs(encounters) do
        if known[e.session] then
            local copy = {}
            for k, v in pairs(e) do copy[k] = v end
            copy.level = level_names(e.level)
            counted[#counted + 1] = copy
        end
    end
    local result = { "Encounters", "Unhurt", "Hurt", "Died" }
    for _, b in ipairs({ { "anomaly type", "kind" }, { "rank", "rank", RANKS }, { "level", "level" } }) do
        out[#out + 1] = "## Encounters by " .. b[1]
        out[#out + 1] = ""
        table_of(out, { (b[1]:gsub("^%l", string.upper)), unpack(result) }, breakdown(counted, b[2], b[3]))
    end
    out[#out + 1] = "These three tables only cover sessions where deaths were logged. "
        .. "Under about 20 encounters, treat a percentage as a hint."
    out[#out + 1] = ""

    out[#out + 1] = "## Sessions"
    out[#out + 1] = ""
    local rows = {}
    for i = #sessions, 1, -1 do
        local r = sessions[i]
        local logged = r.deaths ~= ""
        rows[#rows + 1] = {
            r.session:sub(1, 16), r.setup, level_names(r.levels), num(tonumber(r.minutes), 0), r.encounters,
            logged and r.anomaly_deaths or "not logged", logged and r.deaths or "not logged",
            (r.stalkers_seen or "") ~= "" and r.stalkers_seen or "not logged",
            r.errors, r.crashed, r.note,
        }
    end
    table_of(out, { "Loaded", "Setup", "Levels", "Minutes", "Encounters", "Anomaly deaths", "All deaths",
        "Stalkers seen", "NDA errors", "Crashed", "Note" }, rows)
    return (table.concat(out, "\n"):gsub("\n+$", "\n"))
end

local function read(path)
    local f = io.open(path, "rb")
    if not f then return "" end
    local text = f:read("*a")
    f:close()
    return text
end

local function write(path, text)
    local f = assert(io.open(path, "wb"))
    f:write(text)
    f:close()
end

function M.main(dir, args)
    local sessions = M.from_csv(read(dir .. "/sessions.csv"))
    local encounters = M.from_csv(read(dir .. "/encounters.csv"))
    if args[1] then
        local date, setup, note = args[2], args[3], args[4]
        assert(date and date:match("^%d%d%d%d%-%d%d%-%d%d$"), "give the day the game was launched, as YYYY-MM-DD")
        assert(not setup or setup == "staged" or setup == "normal", "the setup is staged or normal")
        local f = assert(io.open(args[1], "rb"))
        local parsed = M.parse(f:lines(), date)
        f:close()
        print(string.format("%d of %d loads recorded", M.merge(sessions, encounters, parsed, setup, note), #parsed))
        write(dir .. "/sessions.csv", M.to_csv(SESSION_FIELDS, sessions))
        write(dir .. "/encounters.csv", M.to_csv(ENCOUNTER_FIELDS, encounters))
    end
    write(dir .. "/STATS.md", M.report(sessions, encounters))
end

if arg and arg[0] and arg[0]:match("stats%.lua$") and not arg[0]:match("test_stats%.lua$") then
    M.main(arg[0]:match("^(.*)[/\\][^/\\]*$") or ".", arg)
end

return M
