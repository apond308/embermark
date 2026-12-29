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

Four ideas hold it together:

- **Players and bots use the same controls.** Both write to `unit.cmd`, and only `unit.gd` acts on it.
- **People get an edge over bots** in one place, the "people among the bots" part of `ai_director.gd`. `cfg.humans = [n, n]` tells it how many people are on each side.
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
| `ROUNDS=4 tools/balance.sh` | Full bot matches with faction pairs played from both sides: win rates by faction, side and map, lead changes, late captures, weapon kills. One round is 24 matches; judge a change on 96 or more |
| `tools/run.sh 110 --headless res://tools/test_ai_nav.tscn` | Unreachable posts, and the walking distance from each base to every post (lopsided maps) |
| `tools/run.sh 115 --headless --fixed-fps 60 res://tools/test_campaign.tscn -- --speed=8` | Plays a campaign turn from the table through the battle to the result, with its own save file |
| `tools/run.sh 55 --headless --fixed-fps 60 res://tools/test_core.tscn` | Capture, ticket, spawn and hero rules |
| `tools/run.sh 58 --headless --fixed-fps 60 res://tools/test_reserves.tscn -- --auto=proving_ground --f=concord,syndicate --bots=12 --tickets=50 --spectate --speed=8` | Plays a battle to the end and checks that the reinforcement counter always matches the soldiers left |
| `tools/map_shot.sh <map>` | Saves pictures of a world to `shots/` |
| `tools/view_shot.sh <map ...>` | Six eye-level views of each world in one picture, `shots/view_<map>.png` |
| `tools/run.sh 30 --headless --script res://tools/test_aim_assist.gd` | Aim assist checks |
| `tools/run.sh 40 --headless res://tools/test_deploy.tscn -- --auto=windmill_steppe --bots=6 --quit=36 --mode=pad` | Deploy screen by controller (also `keys`, `mouse`). Without `--headless`, `--mode=aim --races=nhar` photographs every zoomed view |
| `tools/run.sh 50 res://tools/test_pad.tscn -- --auto=proving_ground --class=con_warden --quit=22` | Battle with simulated controller input |
| `tools/race_balance.sh` | 48 bot matches: how often each race wins |
| `tools/run.sh 57 --headless --fixed-fps 60 res://tools/test_senses.tscn -- --auto=proving_ground --f=concord,syndicate --class=con_warden --bots=6 --what=notice` | How long bots take to notice and shoot at each distance. `--bots=12 --what=duel --difficulty=0.5` measures the edge a person gets |
| `tools/run.sh 30 --headless res://tools/compile_all.tscn` | Compiles every script with the autoloads in place. Run this first |
| `tools/test_online.sh <name> --secs=40 --lag=0.05 -- --lag=0.05 --loss=0.03` | Two copies of the game play one battle with made-up lag and loss, and what they saw is compared. Host options come before `--`, guest options after it; a second `--` adds a third copy that may join late. Also `--ride`, `--wreck`, `--again`, `--cheat`, `--map=`, `--f0=`, `--f1=`, `--lobby --file=<path>` (through the real lobby); `WINDOWS=1` with `--pics` saves pictures |
| `tools/run.sh 90 --headless res://tools/test_online_pages.tscn -- --role=host --file=<path>` | Uses the Online pages through the real lobby by controller; start a second copy with `--role=guest` for the keyboard |
| `tools/run.sh 40 --resolution 2560x1600 res://tools/test_speed.tscn -- --auto=windmill_steppe --bots=16 --spectate --detail=1` | Time to draw one picture |
| `tools/check.sh <files>` | Parse check; reports false errors for scripts that use `Bus` |
| `tools/run.sh <seconds> <args>` | Runs Godot with a hard time limit |

If a local `.godot_bg` copy of Godot exists, `run.sh` uses it to keep test windows in the background. It is not in the repository, and
the scripts work without it.

After changing `data.gd`, refresh the content reference:

    tools/run.sh 30 --headless --script res://tools/make_content_doc.gd

## Online play

- `scripts/net/net.gd` (autoload `Net`): the room, its people and terms, and starting battles together.
- `scripts/net/battle.gd`: keeps one battle in step. `scripts/net/track.gd` smooths what is seen of others.
- `scripts/net/lobby_client.gd`: finds other players through the lobby and links the games directly with WebRTC (`addons/webrtc_native`), or
  through a relay where a direct link is impossible.

The host runs bots, rules, posts, health and deaths. Everybody's own soldier, and any vehicle they drive, moves on their own computer. A shot
is judged by the shooter's computer against what they see, and the host checks that it was possible. Raise `Net.VERSION` whenever a
change means that old and new builds can no longer play together.

In GDScript, everything after a one-line `if x:` belongs to the `if`, even after a `;`. That has caused several bugs here.

## Building the Mac app

1. Install Godot's 4.8 export templates (Editor > Manage Export Templates).
2. Put the lobby's key in `lobby.key` in the project folder. Git ignores it; **never commit it**. The build packs it into the app.
3. Run `tools/build_mac.sh`. It builds, signs, checks the signature, checks that the app reaches the lobby, and writes `builds/Embermark-mac.zip`.

The app is not notarised by Apple, so on another Mac the first start is refused. Open **System Settings > Privacy & Security**, scroll down
and choose **Open Anyway**.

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
| `--online-check` | Say whether this copy can reach the lobby and link games, then quit |
| `--quit=<seconds>` | Exit after this long |
