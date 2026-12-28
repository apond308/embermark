# Development

GDScript, Godot 4.8, Jolt physics, Forward+ renderer. There are no plugins or dependencies. The full API is in [CONTRACT.md](CONTRACT.md).

## Layout

| Folder | Contents |
|---|---|
| `scripts/core` | Game flow, match rules, command posts, player control, input, global signals (`Bus`) and game data (`Data`) |
| `scripts/units` | Soldier movement, weapons handling, procedural models and animation |
| `scripts/combat` | Damage, projectiles, abilities, deployables and effects |
| `scripts/ai` | Army director, individual bots and navigation |
| `scripts/vehicles` | Vehicle physics, seats, weapons and models |
| `scripts/world` | `map_kit.gd`, which builds levels, plus the surface and sky shaders |
| `scripts/maps` | One script per world |
| `scripts/ui`, `scripts/audio` | Screens and HUD; synthesised effects and music |
| `tools` | Tests, screenshots and generators |

Three ideas hold it together:

- **Players and bots use the same controls.** Both write to `unit.cmd`, and only `unit.gd` acts on it.
- **Systems talk through signals** on `Bus` instead of reaching into each other.
- **Numbers live in `data.gd`.** Tune balance there.

## Adding a world

1. Create `scripts/maps/<id>.gd` with `func build(kit)`. `proving_ground.gd` is the smallest example.
2. Add an `_m(...)` line to `_maps()` in `data.gd`. The campaign map also needs a position and links in `scripts/ui/worlds.gd`.
3. Include a home post for team 0 and one for team 1, with neutral posts (`-1`) between them.
4. Run `tools/map_shot.sh <id>`, then `tools/smoke.sh <id>`, then `tools/make_previews.sh <id>`.

Keep designs original. The rules are in the contract.

## Tests

The scripts expect Godot in `/Applications`.

| Command | Purpose |
|---|---|
| `tools/smoke.sh [map ...]` | Short bot battle per map; fails on script errors, no captures or no kills |
| `HEADLESS=1 tools/smoke.sh` | The same without a window; its fps figures do not measure rendering |
| `tools/balance.sh` | Full bot matches with faction pairs played from both sides |
| `tools/map_shot.sh <map>` | Saves pictures of a world to `shots/` |
| `tools/run.sh 30 --headless --script res://tools/test_aim_assist.gd` | Aim assist checks |
| `tools/run.sh 50 res://tools/test_pad.tscn -- --auto=proving_ground --class=con_warden --quit=22` | Battle with simulated controller input |
| `tools/check.sh <files>` | Parse check; reports false errors for scripts that use `Bus` |
| `tools/run.sh <seconds> <args>` | Runs Godot with a hard time limit |

If a local `.godot_bg` copy of Godot exists, `run.sh` uses it to keep test windows in the background. It is not in the repository, and
the scripts work without it.

After changing `data.gd`, refresh the content reference:

    tools/run.sh 30 --headless --script res://tools/make_content_doc.gd

## Command-line flags

Put these after `--`, for example `tools/run.sh 90 -- --auto=frostworks --spectate --stats --quit=60`.

| Flag | Effect |
|---|---|
| `--auto=<map>` | Start a battle immediately |
| `--f=<faction>,<faction>` | Choose the two armies |
| `--team=0` or `1` | Player's side |
| `--class=<id>` | Deploy the player automatically |
| `--spectate` | Watch without playing |
| `--bots=<n>`, `--tickets=<n>`, `--difficulty=<0..1>` | Battle settings |
| `--no-heroes` | Disable heroes |
| `--fp` | Start in first person |
| `--screen=<name>` | Open a menu screen |
| `--shot=<name>:<seconds>` | Save a screenshot; repeatable |
| `--stats` | Print battle statistics every 5 seconds |
| `--speed=<n>` | Time scale |
| `--quit=<seconds>` | Exit after this long |
