# Workstreams

Player appearance and player movement are developed in parallel, each on its own branch in its own worktree. `main` is the integration branch, and nothing is merged into it without the project owner's approval.

| Workstream | Branch | Folder |
|---|---|---|
| Integration | `main` | `d:\Workspace\Personal Projects\fc trainer` |
| Player appearance | `player-appearance` | `d:\Workspace\Personal Projects\fc-trainer-appearance` |
| Player movement | `player-movement` | `d:\Workspace\Personal Projects\fc-trainer-movement` |

## Rules

- Do appearance work only in the appearance folder, and movement work only in the movement folder.
- Do not merge either branch into `main` without approval. Do not change the other workstream's files without approval.
- Keep each branch reviewable on its own: no unrelated changes, and no refactoring of working systems.
- If a branch has to change a shared file (listed below), say so in the commit message.
- Never check out another branch inside a worktree. Each folder stays on its own branch.

## Who owns what

Appearance owns:
- `assets/characters/`: the model, hair, textures and kit art, plus any new appearance assets.
- `characters/kit.gdshader`.
- `characters/preview/character_preview.*`.
- The look code in `characters/footballer.gd`:
  - `MODEL`, `HAIRS` and `KIT_SHADER`;
  - the kit region constants and the kit colour and `hair_style` variables;
  - `_dress()`, `_kit_mask()`, `_ramp()`, `_tinted()` and `_attach_hair()`.

Movement owns:
- `gameplay/`: locomotion, dribbling, close control, kicks, the gait clock and skill moves.
- `characters/motion_layer.gd` and `characters/in_place_clip.gd`.
- `assets/animations/` and `characters/rokoko_bone_map.tres`.
- `characters/preview/animation_preview.*`.
- The animation code in `characters/footballer.gd`:
  - `LIBRARY` and `IDLE_CLIP`;
  - `_build_tree()`, `update()`, `_run_cycle()` and the contact and close-control functions (`set_contact()`, `_reach_for_ball()`, `_cc_reach()`, `_play_close_control()`, `_reach_foot()`, `_close_control_library()`).

## Shared files

These files affect both workstreams, so change them with care.

- **`characters/footballer.gd`.** Both workstreams' code lives in this one file. Edits to `_ready()`, to the constants and variables at the top, or to the other workstream's functions will conflict.
- **The skeleton:** `characters/quaternius_bone_map.tres` and the model's import settings (`.import` files). Changing bone names, the rest pose or body proportions (height, leg length) changes:
  - how every animation retargets;
  - where the feet meet the ball (the close-control contact offsets in `gameplay/close_control.gd` were measured on the current body);
  - the foot IK and the hip-height measurements.

  Any such change needs a movement check before it is merged.
- **`gameplay/player.gd` and `gameplay/teammate.gd`.** These create the Footballer and set its kit colours and hair. Every Footballer shares one body mesh and one material.
- **Settings, keys, HUD and input:** `project.godot`, `main.gd`, `main.tscn`, `ui/`, `input/`, `camera/` and `world/`. Prefer adding new files to editing these.
- **The documentation:** `README.md` and `assets/README.md` (the licence list). If both branches add assets, both edit the licence list. Add new entries at the end of their section.
- **Repository files:** `.gitignore`, `.gitattributes` and this file. Change them on `main` only.

## Merging

Merge whichever branch is approved first. Before the second branch is merged, merge `main` into it and check it again.

## Godot and worktrees

- **Licensed files are not in git**, so a new worktree doesn't have them.
  - Copy `assets/animations/rohr_soccer/` from the main folder, including its `.import` files. Without it, close control is off.
  - `assets/_archives/` only holds source zips and is not needed.
- **Each folder needs its own import.** The `.godot/` cache is per folder, so run `godot --headless --path . --import` once in a new worktree.
- **Godot sees all three folders as the same project, "FC Trainer".** They show the same window title, and they share one `user://` folder (`%APPDATA%\Godot\app_userdata\FC Trainer`), so the controller settings and mappings are shared.

## Keep the repository private

The Rohr licence forbids redistributing that pack. The appearance work involves a real player's likeness and club and sponsor marks. So do not push this repository, or builds made from it, anywhere public.
