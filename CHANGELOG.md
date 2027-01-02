# Changelog

What changed in this fork since it split from [Priler's mod](https://github.com/Priler/Anomaly_NDA) in May 2026, newest first. There are no numbered releases, so entries go by the date the work was committed.

Work credited to Priler was done in the original mod and merged in here.

## 2027-01-02

### Added
- *Realistic* and *Deadly Zone* presets. Realistic replaces *Sandbox*. Deadly Zone turns squad sharing off, and sets its range to 15 m in case you turn it back on.
- Squad Sharing Range setting, 15 m by default. Before, one stalker noticing an anomaly warned the whole squad wherever they were.
- Anomaly type now affects detection: fire is easier to notice, gravity and steam harder. Both multipliers are settings.
- Stalkers cry out when an anomaly hurts them.
- This changelog, and a table of detection odds in the README.

### Changed
- *Realistic* is now the default for new installs. Anomalies can hurt stalkers at any time, not only while fighting, there is no kill limit, and the mod stays active during emissions. *Conservative* has the old defaults. Settings you already saved don't change.
- The squad's highest-ranked member is now its scout.
- Stalkers start running from moving anomalies at once. They used to finish turning first, which cost up to 3 seconds.
- Stalkers back out of an anomaly while looting, picking up items, or on guard and patrol jobs that used to ignore it. Companions are left alone.
- A stalker remembers every anomaly that hits them, not only the first.

### Fixed
- Anomalies were unblocked too early, or lost their block when a stalker changed jobs, so stalkers walked into them.
- Stalkers closed in between blocked anomalies, or stuck at one that had switched off, are let out.
- Stalkers with a downed ally to help stood still instead of running from a moving anomaly.

## 2026-12-28

### Changed
- Stalkers who notice a moving anomaly coming run before it reaches them. A fireball burns about 0.3 seconds after it touches someone, so running on contact was too late.

## 2026-12-27

### Added
- Keep Anomalies Off Campfires, on by default: new dynamic anomalies aren't placed on top of campfires. Works with Dynamic Anomalies Overhaul and Arrival.
- Flowcharts in the README of how stalkers decide.

### Changed
- Stalkers whose camp or patrol route keeps leading them back into an anomaly move well clear of it instead.

## 2026-12-24

### Added
- Stalkers run from anomalies that move: ghosts, spheres, points, umbras and fireballs.
- Higher ranks take up to 20% less anomaly damage, standing in for the artefacts and drugs only the player can use.

### Changed
- Net, cdf and sloth anomalies are no longer ignored.
- *Community Exclusions* is now called *Faction Exclusions*.

### Fixed
- Outfits and helmets now protect stalkers by the same rules as the player. Before, armor never reduced anything.
- Deaths are counted by what actually killed the stalker. Before, anyone who died within 5 seconds of touching an anomaly counted, even if they were shot.
- Stalkers pacing a short patrol were treated as stuck and sent running.
- Stalkers at a guard post or standing still could keep sprinting with avoidance off.
- Stalkers outside the interaction bubble had their avoidance rebuilt every 2 seconds, so stuck ones never got through.
- Thirteen setting descriptions that no longer matched what the settings do, and the encoding of the Russian text.

## 2026-12-23

### Added
- README.
- Debug Mode logs where a stuck stalker is and what is near them.

## 2026-12-22

### Added
- *Conservative* and *Sandbox* presets.
- Stay Active During Emissions, off by default.
- A test suite that runs outside the game.

### Changed
- A stalker touched by an anomaly backs out first and only sprints if that doesn't work.
- Stalkers on a patrol or other scripted job, or helping a wounded ally, now get out of an anomaly instead of carrying on inside it.
- Anomalies stay registered with the engine, so each stalker's avoidance list works as intended.
- Whether someone is inside an anomaly is tested against its real shape when the engine allows it.
- New defaults: miss chances of 70 / 60 / 50 / 40 / 30 / 20 / 10 / 5% from novice to legend, a combat multiplier of 1.5, 60 seconds of anomaly memory, a 40 second stuck timeout, and Shared Squad Memory on.
- The settings menu is grouped into Detection and Damage pages.
- The main script is split into modules, and files are renamed from `zz_priler_nda_*` to `zz_nda_*`.

### Fixed
- Wounded stalkers are no longer ordered to move.
- Stalkers who were only standing around or fighting no longer count as stuck.

## 2026-08-16

### Changed
- The line logged every 2 seconds in Debug Mode now needs Verbose Debug.

## 2026-07-03

### Added
- Shared Squad Memory: when one squad member notices an anomaly, the others avoid it too. Off by default at first.

## 2026-06-23 to 2026-06-26

### Changed
- Each anomaly is rolled for once per encounter instead of every 2 seconds, so a miss chance is the chance of missing it, not of missing it over and over.
- Only the squad's scout and anyone recently hit probe with bolts.
- A stalker sprinting through an anomaly no longer drags the rest of the squad along.
- A stalker hit for the first time while probing backs out instead of sprinting deeper.

### Fixed
- Stalkers stuttered every 2 seconds while walking near anomalies.
- Stalkers at fixed posts, looting or otherwise excluded from avoidance stood in an anomaly until they died.

## 2026-06-18

### Changed
- Moved onto Priler's NDA v3.0, with this fork's squad-based avoidance put back on top.

**From Priler, 2026-05-30 to 2026-06-18 (NDA v3.0):** the rename from MAI to NDA, interaction bubble, immunity while calmly walking or standing, combat-only damage, grace period, kill limits, death messages and map markers, a grouped settings menu, and reworked handling of Arrival and wall-like anomalies. It also took in two guards from this fork: one against looting corpses inside anomalies, one against healing there.

## 2026-05-22 to 2026-05-24

### Changed
- Avoidance was rebuilt: stalkers are routed around the anomalies they notice, and the engine's own bolt-throwing avoidance is used only where anomalies are sparse. This replaced Smart Bolts.
- Stalkers who take anomaly damage, or make no progress for a while, sprint out.
- Experienced ranks sometimes miss an anomaly instead of never doing so.
- Places the original mod ignored, such as the Wild Territory tunnel, are no longer skipped. Priler put them back on 2026-05-30.

### Fixed
- A visible stutter in stalkers walking near anomalies, caused by resending the same path restrictions.

## 2026-05-19 to 2026-05-21

### Added
- Stalkers don't go to loot a corpse lying inside an anomaly, which used to kill one looter after another.
- Anomaly memory: a stalker who noticed an anomaly doesn't forget it on the next failed roll.
- Stuck stalkers get longer breaks from avoidance each time, and in the end push through.
- A time limit and an on/off setting for Smart Bolts, because the engine never cleans up bolts that stalkers throw.

### Fixed
- The mod's update loop stopped after its first run.
- Leftover Smart Bolts state after loading a save.

## 2026-05-16

### Fixed
- A crash to desktop when path restrictions completely closed a stalker in.

## 2026-05-13

### Added
- Settings for whether Sin and Monolith avoid anomalies and take damage from them.

## 2026-05-07 to 2026-05-12

First changes on top of Priler's MAI as of 2026-01-10. The fork was created on GitHub on 2026-05-11.

### Added
- Smart Bolts: stalkers use the engine's bolt-throwing to probe anomalies.
- Recovery for stalkers who get stuck near anomalies.
- Debug logging for Smart Bolts.

### Changed
- The mod updates on a timer instead of every frame.

### Fixed
- Errors inside the mod were hidden. They are now logged.
- Stalkers at fixed posts had path restrictions added and removed constantly.
- Smart Bolts and path restrictions no longer run on the same stalker at once.
