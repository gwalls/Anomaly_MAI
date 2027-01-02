# NDA - NPCs Die in Anomalies (fork)

A script mod for S.T.A.L.K.E.R. Anomaly and GAMMA. Stalkers notice anomalies, walk around them, throw bolts to probe them, and can be hurt or killed when they get it wrong.

This is a fork of [Priler's NDA](https://github.com/Priler/Anomaly_NDA), which is based on [AllC0r3's original MAI](https://github.com/AllC0r3/Anomaly_MAI). It builds on NDA v3.0 and reworks how stalkers avoid, touch and escape anomalies. See the [changelog](CHANGELOG.md) for what changed and when.

## What the mod does

- **Detection.** A stalker who comes within 20 m of an anomaly gets a chance to notice it. The chance depends on rank, on whether they are standing, walking, running or fighting, and on the anomaly: fire is easier to see, gravity harder. With the Conservative preset, one who is calmly walking or standing always notices.
- **Avoidance.** Noticed anomalies are blocked off in that stalker's pathfinding, so they walk around them. Each squad also has a scout, its highest-ranked member, who probes with bolts.
- **Escape.** A stalker who gets hit backs out of the anomaly, and sprints if that isn't working. One on patrol, whose route may lead straight back in, runs to a spot clear of it instead. One who can't find a way around eventually runs through. Anomalies that move, like ghosts, can't be walked around, so whoever sees one coming, or is hit by one, runs clear of it and of any others nearby. One who is boxed in may slip past, if there is room and they pass their detection roll. A stalker whose camp is in their path keeps away until they move off, and one in a fight, or on the way to help someone, gets clear first. Stalkers who end up closed in between blocked anomalies are let out.
- **Damage.** Anomalies can hurt and kill stalkers, who cry out as they do when shot. Outfits and helmets protect stalkers as well as they would protect you, higher ranks shrug off a little more, and an optional kill limit prevents mass die-offs.
- **Campfires.** New dynamic anomalies aren't placed on top of campfires. This works with Dynamic Anomalies Overhaul and Arrival, and does nothing without either.
- **Healing and looting.** Stalkers don't stop to heal inside an anomaly, or walk into one to loot a corpse. One who touches an anomaly while looting, picking something up or busy around camp drops it and backs out.

Mutants are not affected. Avoidance is switched off in underground labs and a few very small levels.

## How stalkers decide

The first chart runs about every 2 seconds for every active stalker. A touch can interrupt it at any point.

### Near an anomaly

```mermaid
flowchart TD
    start(["Within 20 m of an anomaly"]) --> avoids{{"Do they avoid anomalies at all?"}}
    avoids -- No --> normal["Carry on as normal"]
    avoids -- Yes --> notices{{"Do they notice it?<br/>One roll, by rank, movement<br/>and type of anomaly.<br/>If a squadmate within 15 m knows, they know."}}
    notices -- No --> unaware["Unaware for up to a minute"]
    notices -- Yes --> around["Walk around it.<br/>The squad scout throws bolts."]
    around --> stuck{{"No progress for 40 seconds?"}}
    stuck -- No --> start
    stuck -- Yes --> sprint["Sprint straight through<br/>until they arrive or stop"]
    sprint --> start
```

### Touched by an anomaly

```mermaid
flowchart TD
    touch(["Touched by an anomaly"]) --> hurts{{"Can it hurt them right now?"}}
    hurts -- No --> nothing["Nothing happens"]
    hurts -- Yes --> moves{{"Does this anomaly move?"}}
    moves -- Yes --> next(["See the next chart"])
    moves -- No --> out["Drop everything, back out<br/>and remember it"]
    still{{"Still being hit after 6 seconds?"}}
    still -- No --> avoid["Avoid it from now on"]
    still -- Yes --> clear["Sprint until clear of it"]
    out --> patrol{{"On patrol, and still being hit<br/>after about 4 seconds?"}}
    patrol -- Yes --> spot["Run to a spot<br/>well clear of it"]
    patrol -- No --> still
```

These charts show the default settings, where an anomaly can hurt anyone who isn't [an exception](#who-does-it-differently). With the Conservative preset it can only hurt someone who is fighting, is within 150 m of you, and isn't protected by the kill limit.

### Near one that moves

```mermaid
flowchart TD
    coming(["A ghost, fireball or similar is<br/>about 2 seconds away"]) --> sees{{"Do they pass the detection roll?"}}
    sees -- Yes --> doing{{"What are they doing here?"}}
    sees -- No --> touch(["Touched by it"])
    touch --> doing
    doing -- Fighting --> fight["Run, if it can hurt them"]
    doing -- Passing through --> pass["Run, if it can hurt them,<br/>up to 3 times a minute"]
    doing -- Working at this camp --> camp["Run, as often as needed"]
    fight --> spot{{"Is there a spot away from<br/>every moving anomaly?"}}
    pass --> spot
    camp --> spot
    spot -- Yes --> run["Run there"]
    spot -- No --> slip{{"Room to slip past, and<br/>do they pass the detection roll?"}}
    slip -- Yes --> past["Slip past, and turn back<br/>if it closes in"]
    slip -- No --> stay["Fight on or walk on.<br/>Campers stay and retry."]
    run --> done["12 m clear, or out of time"]
    past --> done
    done --> home{{"Is their camp here?"}}
    home -- No --> back["Back to the fight or the journey"]
    home -- Yes --> wait["Wait nearby and watch it"]
    stay -- Campers --> wait
    wait -- Comes within 8 m --> spot
    wait -- Moves 20 m away --> return["Back to camp"]
```

Someone who can't be hurt by it right now doesn't look out for it.

Ghosts, fireballs and other burst anomalies only hurt stalkers within about 100 m of you. Further away, only stalkers at a camp move out of their way, and only once touched.

### Who does it differently

- **Wounded** stalkers are never told to run or sprint.
- **Campers, sleepers and anyone at a fixed post** don't look for a way around, but still get out if touched.
- **Zombified** don't avoid anomalies or back out. If the hits continue, they sprint.
- **Monolith** avoid anomalies but aren't hurt by them. **Sin** ignore them and aren't hurt.
- **Companions, task targets and key characters** are left alone and aren't hurt.

## How this differs from Priler's NDA

The damage rules, kill limits, heal and loot guards and most of the settings are the ones in Priler's v3.0, with [harsher defaults](#settings). The other differences are mainly in how stalkers behave around anomalies.

### What you'll notice in game

| Situation | Priler's NDA v3.0 | This fork |
|---|---|---|
| A stalker who isn't fighting touches an anomaly | Isn't hurt | Can be hurt or killed (not with the Conservative preset) |
| A stalker is hit by an anomaly | Sprints straight away, in whatever direction they were going | Backs out first, and only sprints if the hits continue |
| A guard or camper is hit by an anomaly | Stays at their post | Gets out |
| A stalker on patrol is hit by an anomaly | Can keep following the route through it | Leaves the route and backs out, and runs well clear if the route keeps leading back in |
| A stalker fails to notice an anomaly | Gets another chance about every 2 seconds | Stays unaware of it for up to a minute, unless they get hit or a squadmate nearby notices it |
| One squad member notices an anomaly | Only that stalker avoids it | Every squadmate within 15 m avoids it (30 m with the Conservative preset, no sharing with Deadly Zone) |
| Bolt throwing | Any stalker, but only where anomalies are sparse | The squad's highest-ranked member and anyone who was just hit, in dense fields too |
| Veterans and higher ranks | Miss few anomalies; masters and legends are immune to damage | Make more mistakes, and nobody is immune because of rank |
| A stalker stuck near an anomaly | Runs through after 20 seconds, even if they were only fighting or standing around | Runs through after 40 seconds of trying to get somewhere |
| Wounded stalkers | Can be ordered to run | Left alone until they are helped |

Overall, stalkers make more believable mistakes and are better at surviving them. By default anomalies can hurt them at any time, not only while fighting as in v3.0, so expect some extra bodies to loot. For fewer, use the Conservative preset. For a more dangerous Zone, use Deadly Zone.

### Settings

- **Presets.** *Realistic* is the default. Anomalies are dangerous at all times, with no kill limit and no distance limit around the player. *Conservative* only lets them hurt stalkers who are fighting within 150 m of you, and at most 3 can die a minute. Every rank up to Veteran also notices more of them, from 30 m instead of 20 m, and warns squadmates within 30 m instead of 15 m. *Deadly Zone* is harsher than Realistic: squadmates don't warn each other, anomalies are only noticed from 15 m, and every rank up to Expert misses even more of them. See the [odds](#detection-odds) below.
- **Fire and gravity multipliers** set how much easier fire (x0.7) and how much harder gravity and steam (x1.3) are to notice.
- **Shared Squad Memory**, on by default, can be turned off. **Squad Sharing Range** sets how close squadmates have to be.
- **Stay Active During Emissions**, on by default. When it's off, the mod pauses during emissions and psi storms, as in v3.0.
- **Keep Anomalies Off Campfires**, on by default. Anomalies already on a map stay until you come back to it after an emission.
- The menu is grouped into Detection and Damage pages. Settings you saved in v3.0 or an earlier version of this fork carry over, so press the Realistic preset if you want the new defaults.

These defaults changed:

| Setting | v3.0 | This fork |
|---|---|---|
| Miss chance, novice to legend (%) | 75 / 50 / 30 / 15 / 10 / 5 / 0 / 0 | 75 / 65 / 55 / 45 / 35 / 20 / 10 / 5 |
| Standing and walking miss multipliers | 0.3 and 0.6 | 0.5 and 1.0 |
| Combat miss multiplier | 3.0 | 1.5 |
| Detection range | 30 m | 20 m |
| Damage only in combat | on | off |
| Walking and standing immunity | on | off |
| Only NPCs within 150 m of you can be hurt | on | off |
| Kill limit | 3 a minute | off |
| Anomaly memory | 30 s | 60 s |
| Stuck timeout | 20 s | 40 s |

### Detection odds

The chance (%) that a stalker on their own notices an anomaly when **walking / running / fighting**, before the fire and gravity multipliers:

| Rank | Conservative | Realistic (default) | Deadly Zone |
|---|---|---|---|
| Novice | 100 / 16 / 0 | 25 / 10 / 0 | 15 / 0 / 0 |
| Trainee | 100 / 28 / 10 | 35 / 22 / 3 | 25 / 0 / 0 |
| Experienced | 100 / 40 / 25 | 45 / 34 / 18 | 40 / 16 / 4 |
| Professional | 100 / 52 / 40 | 55 / 46 / 33 | 50 / 30 / 20 |
| Veteran | 100 / 64 / 55 | 65 / 58 / 48 | 60 / 44 / 36 |
| Expert | 100 / 76 / 70 | 80 / 76 / 70 | 75 / 65 / 60 |
| Master | 100 / 88 / 85 | 90 / 88 / 85 | 90 / 86 / 84 |
| Legend | 100 / 94 / 93 | 95 / 94 / 93 | 95 / 93 / 92 |

In Conservative and Realistic, squadmates nearby share what they notice, so a squad's odds are better than these.

The [detection chances spreadsheet](https://docs.google.com/spreadsheets/d/1dHQrwM5JwFEo5leo4NzJjmStmXrm90Z5JTi6ONKOMCY/edit?usp=sharing) (view only) has the formulas behind these numbers, the odds for a whole squad, and a comparison between presets. To switch presets or try your own numbers, [make your own copy](https://docs.google.com/spreadsheets/d/1dHQrwM5JwFEo5leo4NzJjmStmXrm90Z5JTi6ONKOMCY/copy), which needs a Google account.

### Under the hood

- Anomaly zones stay registered with the engine. v3.0 could unregister them, which made the engine ignore a stalker's avoidance list or block far too much.
- The mod only removes path restrictions it added itself. v3.0 also removed the engine's own, which could leave a stalker standing inside an anomaly.
- "Inside an anomaly" is tested against the zone's real shape instead of a flat 4 or 5 m distance.
- Files are renamed from `zz_priler_nda_*` to `zz_nda_*`, the main script is split into modules, and there is a test suite.

## Installing

1. If you have Priler's NDA or MAI installed, disable or remove it. The file names differ, so both would load.
2. Download this repository as a ZIP and install it with Mod Organizer 2, or copy `gamedata` into its own mod folder.
3. Adjust the settings in the Mod Configuration Menu under **NDA - NPCs Die in Anomalies**. Without MCM, the mod uses its defaults.

The [modded exes](https://github.com/themrdemonized/xray-monolith) are recommended. The mod checks for the engine functions it needs and falls back to simpler behaviour when they're missing, but it has only been tested on the modded exes (MT build 2026.12.16).

## Known issues

- Stalkers in smart cover can be slower to react to an anomaly than others.
- A stalker in the middle of an animation, such as sitting or searching a body, finishes it before running.
- A stalker sent to a lookout post on the far side of blocked anomalies can stand around instead of going there.
- The sprint after repeated hits has no direction, so it can cross the middle of the anomaly. Running from a moving anomaly can also lead through a still one.
- Some anomalies can't be blocked in pathfinding because their shape doesn't cover any walkable ground the AI knows about. Stalkers rely on bolts and backing out there.

## For developers

Run the tests from the repository root:

```
luajit tests/run.lua
```

They run outside the game, using stand-ins for the engine functions.

Turn on **Debug Mode** in the settings to write `[NDA]` lines to the game log. Verbose Debug adds much more and is rarely needed. `playtests/stats.lua` turns a game log into statistics.

## Credits

- **AllC0r3** - original mod and idea
- **Priler** - NDA, up to v3.0

Released under the [MIT License](LICENSE).
