# Embermark: engineering contract
Original large-scale battle game in Godot 4.8 (GDScript, Jolt, Forward+). Two AI armies fight over command posts; the player
is one soldier among them. Everything (models, textures, sounds, music, UI) is generated from code. No downloaded assets.

## Originality (hard rule)
Embermark is its own universe. Do not imitate Star Wars or any other franchise: no lookalike characters, helmets, armour,
vehicles, weapons, creatures, places, level layouts, logos, UI art, sound signatures, musical themes or names. No glowing
swords, no telekinesis, no white-plated troopers, no walkers shaped like known ones. Design from the blurbs in data.gd.
Twelve races, one per world: see scripts/core/races.gd for story, trait and kit, and scripts/units/race_parts.gd for bodies.

## Art direction
Many planets, many peoples. Every world has its own strong palette and must be recognisable from a thumbnail.
- Drowned Timberline is the one grey, snowy, concrete world. Fungal Reach is deep green forest. Tidal Foundry is yellow sand and blue sea.
  Kitehold terracotta and teal, Windmill Steppe gold, Choral Canyon rose and violet, Mirror Flats pink and blue, Slag Terraces black and
  orange, Lantern Deep dark teal and purple, Archive Ring brass and wood with a green garden, Frostworks clear blue ice, Emberfall dark red.
- Color is rich but not loud. map_kit.gd eases it centrally (GRADE_SAT); a map can ask for less with the env option "sat".
- PS2-era detail: worn, layered surfaces and grounded proportions. Never flat, toy-like or cartoonish.
- Races differ in body, not only in color: head shape, limbs, feet, posture. No shared sea or sailor theme.
- UI: dark gunmetal and off-white with one ember accent.
- The originality rule applies in full.

## Already written: read first, do not rewrite
scripts/core/data.gd (autoload Data), scripts/core/bus.gd (autoload Bus), scripts/world/map_kit.gd,
scripts/maps/proving_ground.gd (example), tools/run.sh, tools/map_shot.sh, tools/check.sh.
If one has a real bug, make the smallest fix and report it.

## Rules
- Edit only files you own. Need something elsewhere? Use this contract's API and mention the gap in your report.
- No `class_name` (parallel agents share the import cache). Load by path. For another agent's file use runtime `load()`,
  never `preload()`, and tolerate its absence during your own tests.
- Units metres, Y up, forward is -Z at yaw 0: forward = Vector3(-sin(yaw), 0, -cos(yaw)). Yaw/pitch in radians.
- Physics layers (bit values): world 1, units 2, vehicles 4, deployables 8.
- Target 60 fps on an M4 with 40 soldiers: share meshes/materials, cap particles, no per-frame allocation storms or
  per-frame get_nodes_in_group. Use typed GDScript where types are known. Always check is_instance_valid on stored nodes.
- Test with a real run and look at your own screenshots with Read. Put test scenes in tools/test_<yourarea>.* and images in
  shots/ with your area prefix. Always use tools/run.sh (hard timeout). Never leave Godot running. Never kill others' processes.
- Never install software, use the network, or touch files outside ~/embermark.

## Files and owners
| Area | Files |
|---|---|
| core | scripts/core/{main,match,command_post,player_controller,input_setup}.gd |
| unit | scripts/units/{unit,soldier_model}.gd |
| combat | scripts/combat/{combat,projectile,abilities,deployables,fx}.gd |
| ai | scripts/ai/{ai_director,bot_brain,nav}.gd |
| vehicles | scripts/vehicles/{vehicle,vehicle_model}.gd |
| maps | scripts/maps/<id>.gd |
| ui | scripts/ui/*.gd, scripts/audio/*.gd |

## Match node (core): scripts/core/match.gd extends Node3D
Created by main.gd. `setup(cfg)` before add_child. cfg = {map:String, factions:[id,id], player_team:int(0/1, or -1 to spectate),
bots_per_team:int=16, tickets:int=150, tickets_by_team:[int,int] (optional, uneven start),  difficulty:float 0..1, heroes:bool, mode:"conquest"}.
Fields: `cfg, kit, units:Array, vehicles:Array, posts:Array, tickets:Array[int,int], player (Unit or null), controller, combat, ai, nav, hud,
start_tickets:Array[int,int], elapsed:float, over:bool, stats:Dictionary` (unit instance id -> {name,team,kills,deaths,captures,score}).
Methods:
- `spawn_unit(class_id, team, pos, yaw, is_player=false) -> Unit` ; `faction_of(team)->String` ; `team_color(team)->Color`
- `posts_of(team)->Array` ; `open_posts(team)->Array` (own posts not under attack, or all of them if every one is: where reinforcements may arrive) ; `spawn_point(post)->Vector3` (safe random ground point) ; `enemies_near(pos, team, radius)->Array`
- `request_player_spawn(class_id, post)` ; `player_switch_to_spectate()` ; `hero_available(team)->Array[String]`
Children nodes: World (holder of the map), Units, Vehicles, Projectiles, Fx.
Rules: `tickets[team]` is everyone that army has left, on the field or waiting, and is never below `alive_count(team)`. A death costs 1, a spawn nothing; `spawn_unit` returns null when `waiting(team)` is 0 (one place is kept for a player who is about to deploy, see `player_may_deploy()`). Holding more than half the posts drains 1 waiting enemy per 4 s (per 2 s for a side trailing by 8% of its starting tickets, per 6 s for one leading by as much). A side loses at 0 tickets,
or after 15 s with no posts and no living units. Heroes unlock per team at score thresholds, one alive per team, 1 life each unlock.
Vehicles respawn at pads 30 s after destruction; pad team -1 uses the owner of the nearest post. Units under kit.kill_y die; units
outside kit.bounds get a 8 s warning then die. Skip vehicle pads whose class the MAPS entry disables.

## Command post (core): Node3D
Fields `id, post_name, team(-1/0/1), radius, progress(0..1), capturing_team, contested`. 8 s to neutralise, then 8 s to take, faster with more
units (cap 4x), frozen when contested; a side with at least twice the numbers is not contested but works at 0.6 speed. `under_attack()->bool`. Visual: an original tall "ember brazier" pylon whose flame/banner takes the team colour.

## Unit (unit): scripts/units/unit.gd extends CharacterBody3D (layer 2, mask 1|4|8), origin at feet
`setup(match, class_id, team, is_player)` before add_child.
Fields: `match, class_id, def, faction, team, is_player, is_hero, unit_name, hp, max_hp, alive, yaw, pitch, crouching, sprinting, aiming, grounded,
energy(0..100 stamina), weapons:[{id,def,mag,reserve,heat,next_time,reloading_until}], weapon_index, grenades, ability_ready_at, vehicle(null), seat,
cmd:Dictionary, brain, model, spawned_at, last_attacker, last_hit_time, cloaked, buffs:Dictionary, squad`.
cmd is the ONLY way players and bots control a unit (written each physics tick before the unit reads it):
{move:Vector2 (x right, y forward, local to yaw), jump, crouch, sprint, fire, aim, reload, grenade, ability, use, weapon:int(-1 none)}.
yaw/pitch are set directly by the controller. fire/jump/grenade/ability/use are held booleans; the unit does edge detection.
Methods: `take_damage(amount, attacker, weapon_id, hit_pos:=Vector3.ZERO, headshot:=false)`, `heal(amount, healer)`, `add_ammo()`, `eye_pos()`,
`aim_dir()->Vector3`, `muzzle_pos()->Vector3`, `current_weapon()->Dictionary`, `die(killer, weapon_id)`, `launch(vel:Vector3)`.
Weapon firing timing/ammo/reload lives in unit.gd, which calls `match.combat.fire(...)`. `use` near a vehicle enters it; in one, exits.
Dodge roll: crouch while sprinting. Health regenerates only via healing. mag 0 in a weapon def means unlimited ammo.

## Soldier model (unit): scripts/units/soldier_model.gd extends Node3D
`build(class_id, team_color)`; `animate(delta, unit)`; `play(name)` names fire, reload, throw, melee, hit, die, ability; `muzzle:Node3D`; `set_cloak(b)`; `set_first_person(b)`.
All 20 classes and 8 heroes must be distinct in silhouette. Procedural limb animation. Few meshes per soldier, cached per class.

## Combat (combat): scripts/combat/combat.gd extends Node, `setup(match)`
- `fire(shooter, weapon_id, origin, dir, team, extra:={})` all kinds; applies spread and pellets. shooter may be a Unit or a Vehicle; extra.attacker = responsible Unit.
- `throw_grenade(unit)` ; `use_ability(unit)` ; `explode(pos, radius, damage, attacker, team, weapon_id, vs_vehicle:=1.0, exclude:=null)`
- `line_of_sight(from, to)->bool` ; pooled projectiles moved by raycast, no physics bodies. No friendly fire; explosions hurt their owner at 50%.
Hits call `take_damage` on Units, Vehicles and deployables (same signature). fx.gd listens to Bus and draws tracers, impacts, explosions, muzzle flashes,
ability effects, death effects. A deployable is a StaticBody3D on layer 8 with `team, hp, take_damage(...)`.

## AI (ai)
ai_director.gd extends Node, `setup(match)`: fills both teams to bots_per_team (respawn waves of ~9 s, sooner for the side with fewer posts, brought in one soldier per tick), balances classes, assigns goals (attack/defend posts, take
vehicles, hero use), staggers brain thinking. bot_brain.gd: `setup(unit, director)`, `think(delta)`, `drive(delta)`; writes only unit.cmd/yaw/pitch, or vehicle.cmd when driving.
nav.gd: `setup(match)`, bakes a NavigationMesh from kit.body at runtime (agent radius 0.5, max climb 0.5, slope 48), `path(from,to)->PackedVector3Array`, `is_ready()`, straight-line fallback.
Bots must unstick themselves, use cover a little, notice people gradually (distance, angle, movement, noise), aim imperfectly by difficulty, use abilities and grenades sensibly, and never see through walls.

## Vehicle (vehicles): scripts/vehicles/vehicle.gd extends CharacterBody3D (layer 4, mask 1|4)
`setup(match, vehicle_id, team, pos, yaw)`. Fields `vid, def, team, hp, max_hp, alive, seats:Array[Unit or null], yaw, pitch, roll, aim_yaw, aim_pitch, cmd, pad`.
cmd {throttle:-1..1, steer:-1..1 (right +), lift:-1..1, fire, alt_fire, aim_yaw, aim_pitch, gunner_fire, gunner_yaw, gunner_pitch, boost}.
Methods `take_damage` (as Unit), `can_enter(unit)`, `enter(unit)->bool`, `exit(unit)`, `seat_of(unit)->int`, `camera_anchor(seat)->Transform3D`, `repair(amount)`, `speed_now()->float`.
Riders are hidden, non-colliding and follow the vehicle. Destroyed = explosion, riders die, wreck briefly, Bus.vehicle_destroyed. Empty vehicles can be taken by either team.
Flyers: hover-capable, throttle forward, land to exit. Ramming hurts enemies.

## Player controller (core)
Third-person over-the-shoulder camera by default, V toggles first person, collision-aware boom, aim zoom, vehicle cameras, mouse capture. WASD, mouse, Space jump, C/Ctrl crouch,
Shift sprint, LMB fire, RMB aim, R reload, G grenade, F ability, E use, 1/2 or wheel weapon, Tab scoreboard, M map, Esc pause. Gamepad also supported.
Aim converges on what the camera centre ray hits.

## UI and audio (ui)
main.gd owns flow: title -> (instant action | campaign | settings | codex) -> loading -> match + hud -> results. Screens are Controls built in code:
title.gd, instant.gd (map, factions, side, bots, difficulty), campaign.gd (planet-by-planet conquest over the 12 worlds, turn based, saved in user://campaign.json),
codex.gd (3D viewer of every soldier, hero, vehicle), settings.gd (user://settings.cfg: volume, sensitivity, invert, fov, shadows), results.gd, hud.gd, spawn_screen.gd (two steps: pick a post on the
overhead map, then pick a unit, which deploys; reads pad, keys and mouse itself, no focus), pause.gd. Each screen emits `navigate(screen:String, payload:Dictionary)`; main.gd switches. hud has `setup(match)`.
screen names: "title","instant","campaign","codex","settings","match"(payload=cfg),"results"(payload=result),"quit".
sfx.gd extends Node (created by main as child "Sfx"): synthesises AudioStreamWAV at startup for every `sound` id in Data.WEAPONS plus explosions, impacts, steps, vehicles, UI, captures;
listens to Bus; pooled 3D players. music.gd: generative original music, `play(mood)` with "menu","battle","tense","victory","defeat", one timbre family per faction.

## Command-line flags (core, for tests): after `--`
`--auto=<map>` starts a match straight away; `--f=concord,syndicate`; `--bots=12`; `--spectate`; `--shot=<name>:<sec>` (repeatable) saves shots/<name>.png at match time;
`--quit=<sec>`; `--speed=<n>` time scale; `--screen=<name>` opens a menu screen; `--stats` prints every 5 s: fps, tickets, post owners, units alive, kills. `--class=<id>` auto-deploys the player.

## Online additions

- `match.people` maps a person's id to their name, team and soldier; `match.me` is the person at this computer (1 offline). `unit.person` is 0 for bots.
- Test `unit.person != 0` for "a person", and `unit.is_player` only for "the person at this computer".
- `match.net` is null offline. `match.guest` is true on a guest, where rules, bots and damage must not run: ask the host through `match.net`.
- Every soldier, vehicle and placed thing has the same `nid` on all computers.
- `combat.mode` says what an attack may do: REAL, GHOST (show only) or MINE (report hits to the host).
- Worlds must be built from fixed seeds, or guests would see different ground.
