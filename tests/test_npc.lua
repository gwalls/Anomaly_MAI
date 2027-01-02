local dir = debug.getinfo(1, "S").source:match("^@(.*)[/\\][^/\\]*$") or "."
package.path = dir .. "/?.lua;" .. package.path
local H = require("harness")
local t = H.suite("npc")
local MOVE, IDS = H.move, H.ids

local w = H.new()
local npc = w:mod("npc")

local plain = w:npc({ id = 10, name = "plain" })
local story = w:npc({ id = 11 })
w.story[11] = "esc_someone"
local trader = w:npc({ id = 12 })
trader._trader = true
local companion = w:npc({ id = 13, info = { "npcx_is_companion" } })
local escort = w:npc({ id = 14, info = { "npcx_beh_escort_target" } })

t.eq(npc.is_ignore_npc(plain), false, "a plain stalker is not ignored")
t.eq(npc.is_ignore_npc(story), true, "a story NPC is ignored")
t.eq(npc.is_ignore_npc(trader), true, "a trader is ignored")
t.eq(npc.is_companion_npc(companion), true, "companion info is recognised")
t.eq(npc.is_companion_npc(plain), false, "a plain stalker is not a companion")
t.eq(npc.is_companion_npc(nil), false, "nil is not a companion")
t.eq(npc.is_task_target_npc(story), true, "a story NPC is a task target")
t.eq(npc.is_task_target_npc(escort), true, "an escort target is a task target")
t.eq(npc.is_task_target_npc(plain), false, "a plain stalker is not a task target")
t.eq(npc.get_npc_community(plain), "stalker", "community is read from the NPC")
t.eq(npc.get_npc_community(nil), nil, "no community for nil")

plain._move = MOVE.walk
t.eq(npc.is_safe_immune_state(plain), true, "walking is immune by default")
w.settings.walking_immunity = false
t.eq(npc.is_safe_immune_state(plain), false, "walking immunity follows its option")
plain._move = MOVE.stand
t.eq(npc.is_safe_immune_state(plain), true, "standing is immune by default")
plain._enemy = {}
t.eq(npc.is_safe_immune_state(plain), false, "never immune in combat")
plain._enemy = nil
plain._move = MOVE.run
t.eq(npc.is_safe_immune_state(plain), false, "running is never immune")

local camper = w:npc({ id = 15, scheme = "camper" })
local walker = w:npc({ id = 16, scheme = "walker" })
t.eq(npc.is_static_post_npc(camper), true, "camper is a static post")
t.eq(npc.is_static_post_npc(walker), false, "walker is not a static post")
t.eq(npc.is_static_post_npc(plain), false, "no scheme is not a static post")

local monolith = w:npc({ id = 17, community = "monolith" })
local zombie = w:npc({ id = 18, community = "zombied" })
t.eq(npc.should_add_restrictions(plain), true, "a plain stalker is routed")
t.eq(npc.should_add_restrictions(camper), false, "a static post is not routed")
t.eq(npc.can_evade(camper), true, "but a static post may still evade")
t.eq(npc.can_evade(companion), false, "a companion may not evade")
t.eq(npc.can_evade(zombie), false, "nor may an opted-out faction")
t.eq(npc.should_add_restrictions(companion), false, "a companion is not routed")
t.eq(npc.should_add_restrictions(story), false, "a story NPC is not routed")
t.eq(npc.should_add_restrictions(zombie), false, "zombies are not routed by default")
t.eq(npc.should_add_restrictions(monolith), true, "monolith is routed by default")
w.settings.monolith_ignore_restrictions = true
t.eq(npc.should_add_restrictions(monolith), false, "monolith routing follows its option")

local lead = w:npc({ id = 20 })
local second = w:npc({ id = 21 })
w:squad("s", { lead, second })
t.eq(npc.is_squad_scout(lead), true, "the lowest id is the scout among equals")
t.eq(npc.is_squad_scout(second), false, "a higher id is not the scout")
second._rank = "trainee"
t.eq(npc.is_squad_scout(second), true, "a higher rank beats a lower id")
t.eq(npc.is_squad_scout(lead), false, "and there is only one scout")
second._alive = false
t.eq(npc.is_squad_scout(lead), true, "the scout role passes on when the scout dies")
second._alive, second._rank = true, "novice"
lead._alive = false
t.eq(npc.is_squad_scout(second), true, "to whoever is left")
t.eq(npc.is_squad_scout(plain), true, "a solo stalker is its own scout")

t.eq(npc.is_wounded(plain), false, "healthy is not wounded")
plain._wounded = true
t.eq(npc.is_wounded(plain), true, "wounded is detected")
t.eq(npc.is_travelling(plain), false, "a wounded stalker is not travelling")
plain._wounded = false

plain._move = MOVE.walk
t.eq(npc.is_parked(plain), false, "walking to somewhere is not parked")
t.eq(npc.is_travelling(plain), true, "walking to somewhere is travelling")
plain._target_move = MOVE.stand
t.eq(npc.is_parked(plain), true, "told to stand is parked")
plain._target_move = nil
plain._path_done = true
t.eq(npc.is_parked(plain), true, "path completed is parked")
t.eq(npc.is_travelling(plain), false, "parked is not travelling")
plain._path_done = false

do
    local storage = w.G.db.storage
    local before = storage[plain:id()]
    local function pose(name) storage[plain:id()] = { state_mgr = { target_state = name } } end
    plain._target_move = MOVE.walk
    plain._move = MOVE.stand
    pose("guard")
    t.eq(npc.is_parked(plain), true, "standing guard is parked, even when told to walk")
    t.eq(npc.is_travelling(plain), false, "and not travelling")
    pose("patrol")
    t.eq(npc.is_parked(plain), false, "someone pinned in place on patrol is not parked")
    pose("idle")
    t.eq(npc.is_parked(plain), false, "nor is one whose pose says nothing about movement")
    pose("a_pose_from_another_mod")
    t.eq(npc.is_parked(plain), false, "or whose pose is unknown")
    plain._move = MOVE.walk
    pose("guard")
    t.eq(npc.is_parked(plain), false, "or a guard who is walking")
    storage[plain:id()] = before
    plain._target_move = nil
end
plain._enemy = {}
t.eq(npc.is_travelling(plain), false, "fighting is not travelling")
plain._enemy = nil

t.eq(npc.npc_inside_anomaly(plain), false, "outside reads false")
plain._inside = true
t.eq(npc.npc_inside_anomaly(plain), true, "inside reads true")
t.eq(w:count("inside_anomaly%(%) available"), 1, "engine support is reported once")

t.eq(npc.get_rank_miss_chance(plain), 70, "novice default miss chance")
plain._rank = "legend"
t.eq(npc.get_rank_miss_chance(plain), 5, "legend default miss chance")
w.settings.rank_legend_miss_chance = 12
t.eq(npc.get_rank_miss_chance(plain), 12, "miss chance follows its option")
t.eq(npc.get_rank_miss_chance(nil), 50, "fallback miss chance for an invalid NPC")

plain._move = MOVE.stand
t.eq(npc.get_movement_state_multiplier(plain), 0.3, "standing multiplier")
t.eq(npc.get_movement_state_name(plain), "standing", "standing name")
plain._move = MOVE.walk
t.eq(npc.get_movement_state_multiplier(plain), 0.7, "walking multiplier")
plain._move = MOVE.run
t.eq(npc.get_movement_state_multiplier(plain), 1.3, "running multiplier")
t.eq(npc.get_movement_state_name(plain), "running", "running name")
plain._enemy = {}
t.eq(npc.get_movement_state_multiplier(plain), 1.5, "combat multiplier")
t.eq(npc.get_movement_state_name(plain), "combat", "combat name")
plain._enemy = nil

plain._rank, plain._move = "trainee", MOVE.stand
t.eq(npc.get_running_miss_chance(plain), 78, "running odds even while standing")
plain._enemy = {}
t.eq(npc.get_running_miss_chance(plain), 90, "combat odds in a fight")
plain._enemy = nil

for section, want in pairs({
    zone_mine_thermal_average = 0.7, zone_zharka_static_strong = 0.7, zone_zhar = 0.7, fireball_zone = 0.7,
    zone_mine_gravitational_weak = 1.3, zone_mosquito_bald_strong = 1.3, zone_mine_springboard = 1.3,
    zone_mine_steam_weak = 1.3, zone_mine_electric_average = 1.0, zone_witches_galantine = 1.0,
    zone_mine_acidic_weak = 1.0, zone_mine_chemical_average = 1.0, zone_mine_ghost = 1.0,
}) do
    t.eq(npc.get_type_multiplier(section), want, "type multiplier of " .. section)
end
t.eq(npc.miss_for_anomaly(60, "zone_mine_thermal_weak"), 42, "fire is easier to notice")
t.eq(npc.miss_for_anomaly(60, "zone_mine_gravitational_weak"), 78, "gravity is harder")
t.eq(npc.miss_for_anomaly(105, "zone_mine_gravitational_weak"), 100, "never above 100%")
t.eq(npc.miss_for_anomaly(60, nil), 60, "an unknown type uses the plain miss chance")
w.settings.fire_miss_multiplier = 1.0
t.eq(npc.miss_for_anomaly(60, "zone_mine_thermal_weak"), 60, "the multiplier follows its option")
w.settings.fire_miss_multiplier = nil

t.eq(npc.move_name(MOVE.stand), "stand", "move name stand")
t.eq(npc.move_name(99), "?", "unknown move name")

plain._action = IDS.action_alife_planner
plain._sub_action = 4
t.eq(npc.engine_action_name(plain), "alife/4", "alife sub-action")
plain._action = IDS.action_anomaly_planner
plain._sub_action = IDS.get_out_of_anomaly
t.eq(npc.engine_action_name(plain), "anomaly/get_out", "anomaly get-out")
plain._sub_action = IDS.detect_anomaly
t.eq(npc.engine_action_name(plain), "anomaly/detect", "anomaly detect")
plain._action = IDS.action_combat_planner
t.eq(npc.engine_action_name(plain), "combat", "combat planner")
plain._action = 3865
t.eq(npc.engine_action_name(plain), "script/3865", "script action")

plain.health = 0.456
t.eq(npc.health_text(plain), "0.46", "health is formatted")
t.eq(npc.health_text({}), "?", "no health reads as unknown")

w.G.db.storage[10] = { active_scheme = "walker", state_mgr = { target_state = "guard" } }
plain._move = MOVE.stand
plain._target_move = MOVE.walk
t.eq(npc.motion_text(plain),
    "action=script/3865 move=stand target=walk path_done=false enemy=false scheme=walker state=guard",
    "motion text lists what the NPC is doing")

t.done()
