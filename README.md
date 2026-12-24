# NDA - NPCs Die in Anomalies (fork)

A script mod for S.T.A.L.K.E.R. Anomaly and GAMMA. Stalkers notice anomalies, walk around them, throw bolts to probe them, and can be hurt or killed when they get it wrong.

This is a fork of [Priler's NDA](https://github.com/Priler/Anomaly_MAI), which is based on [AllC0r3's original MAI](https://github.com/AllC0r3/Anomaly_MAI). It builds on NDA v3.0 and reworks how stalkers avoid, touch and escape anomalies.

## What the mod does

- **Detection.** A stalker who comes within 30 m of an anomaly gets a chance to notice it. The chance depends on rank and on whether they are standing, walking, running or fighting. By default, a stalker who is calmly walking or standing always notices.
- **Avoidance.** Noticed anomalies are blocked off in that stalker's pathfinding, so they walk around them. Each squad also has a scout who probes with bolts.
- **Escape.** A stalker who gets hit backs out of the anomaly, and sprints if that isn't working. One who can't find a way around eventually runs through.
- **Damage.** Anomalies can hurt and kill stalkers. Outfit protection counts, and a kill limit prevents mass die-offs.
- **Healing and looting.** Stalkers don't stop to heal inside an anomaly, or walk into one to loot a corpse.

Mutants are not affected. Avoidance is switched off in underground labs and a few very small levels.

## How this differs from Priler's NDA

The damage rules, kill limits, heal and loot guards and most of the settings are the ones in Priler's v3.0. The differences are mainly in how stalkers behave around anomalies.

### What you'll notice in game

| Situation | Priler's NDA v3.0 | This fork |
|---|---|---|
| A stalker is hit by an anomaly | Sprints straight away, in whatever direction they were going | Backs out first, and only sprints if the hits continue |
| A guard or camper is hit by an anomaly | Stays at their post | Gets out |
| A stalker on patrol is hit by an anomaly | Can keep following the route through it | Leaves the route and backs out |
| A stalker fails to notice an anomaly | Gets another chance about every 2 seconds | Stays unaware of it for up to a minute, unless they get hit or a squadmate notices it |
| One squad member notices an anomaly | Only that stalker avoids it | The whole squad avoids it |
| Bolt throwing | Any stalker, but only where anomalies are sparse | The squad's scout and anyone who was just hit, in dense fields too |
| Veterans and higher ranks | Miss few anomalies; masters and legends are immune to damage | Make more mistakes, and nobody is immune because of rank |
| A stalker stuck near an anomaly | Runs through after 20 seconds, even if they were only fighting or standing around | Runs through after 40 seconds of trying to get somewhere |
| Wounded stalkers | Can be ordered to run | Left alone until they are helped |

Overall, stalkers make more believable mistakes and are better at surviving them. With the default settings they still only take anomaly damage while fighting, as in v3.0, so you shouldn't find many extra bodies to loot. For a deadlier Zone, use the Sandbox preset.

### Settings

- **Presets.** *Conservative* is the default. *Sandbox* makes anomalies dangerous at all times, with no kill limit and no distance limit around the player.
- **Shared Squad Memory**, on by default, can be turned off.
- **Stay Active During Emissions**, off by default. When it's off, the mod pauses during emissions and psi storms, as in v3.0.
- The menu is grouped into Detection and Damage pages. Settings you saved in v3.0 carry over.

These defaults changed:

| Setting | v3.0 | This fork |
|---|---|---|
| Miss chance, novice to legend (%) | 75 / 50 / 30 / 15 / 10 / 5 / 0 / 0 | 70 / 60 / 50 / 40 / 30 / 20 / 10 / 5 |
| Combat miss multiplier | 3.0 | 1.5 |
| Anomaly memory | 30 s | 60 s |
| Stuck timeout | 20 s | 40 s |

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

- A stalker whose patrol is only a few metres long, next to an anomaly, can be mistaken for being stuck. They then jog back and forth at their post and stop avoiding anomalies until none are nearby.
- Stalkers using camp, camper or smart cover behaviour, or looting a corpse, can be slower to react to an anomaly than those on patrol.
- Some anomalies can't be blocked in pathfinding because their shape doesn't cover any walkable ground the AI knows about. Stalkers rely on bolts and backing out there.

## For developers

Run the tests from the repository root:

```
luajit tests/run.lua
```

They run outside the game, using stand-ins for the engine functions.

Turn on **Debug Mode** in the settings to write `[NDA]` lines to the game log. Verbose Debug adds much more and is rarely needed.

## Credits

- **AllC0r3** - original mod and idea
- **Priler** - NDA, up to v3.0

Released under the [MIT License](LICENSE).
