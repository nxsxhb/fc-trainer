# Third-party assets (M3)

This folder holds downloaded character and animation assets for M3. As of M3 step 3 the game uses them: `res://characters/footballer.gd` builds the rigged player and teammates from them. If they are missing, the game falls back to the old procedural bodies.

- **Characters** are imported, as of M3 step 1. The game uses the male body with two hairstyles, Simple Parted and Buzzed. The body's vertex colours are white and unused, so `footballer.gd` overwrites them at load time with the kit mask.
- **Animations** are imported, as of M3 step 2. `UAL1_Standard.glb` is imported as an AnimationLibrary, retargeted with the same bone map. It is used by `res://characters/footballer.gd`. Its import also sets "Remove Tracks / Unimportant Positions" on, so only the Hips keep a position track. "Except Bone Transform" and "Unmapped Bones" stay off, because turning them on in Godot 4.8 causes hundreds of "p_track out of bounds" errors.
- **Not imported:** `animations/quaternius_ual1/root_motion/` and `_archives/` each have a `.gdignore` file.

The character, hair and the humanoid bone map share the import settings below:

- The bone map is `res://characters/quaternius_bone_map.tres`.
- The skeleton is renamed to `GeneralSkeleton`.
- The rest fixer uses Overwrite Axis.

These settings are set in each `.gltf.import` file. The character's two missing textures were fixed by copying existing files, so the pack's original files are unchanged.

## Contents

| Folder | Asset | Source | Licence |
|---|---|---|---|
| `characters/quaternius_base_male/` | Universal Base Characters, Standard (free) tier: the male "Superhero" body, two hairstyles and eyebrows | https://quaternius.itch.io/universal-base-characters | CC0 1.0 (public domain). Commercial use allowed. No attribution required. |
| `animations/quaternius_ual1/` | Universal Animation Library, Standard (free) tier: 43 clips, as `UAL1_Standard.glb` (in place) and `UAL1_Standard_RM.glb` (root motion) | https://quaternius.itch.io/universal-animation-library | CC0 1.0 (public domain). Commercial use allowed. No attribution required. |
| `animations/rohr_soccer/` | Free mocap pack 05: Soccer, by Anderson Rohr. 8 of its 21 clips, Rokoko Default skeleton: Dribble 01–03, Juggling 01, Side Foot Kick, Power Kick, Penalty Kick 01–02 | https://andersonrohr.gumroad.com/l/mocap_pack5 (downloaded by the user on 2026-12-23) | Free for personal and commercial projects. Attribution not required. It may not be redistributed, resold or repackaged as a standalone product. |
| `characters/ronaldo_2008/` | The player's modelled look (Moscow final, 21 May 2008). Body and limb skin start from MakeHuman's base mesh and system assets. The head is MakeHuman's base head, reshaped by hand; its eyes, lashes and face textures are our own, as are the hair, kit and boots. | MPFB 2.0.18, https://github.com/makehumancommunity/mpfb2, and the "MakeHuman system assets" pack, https://static.makehumancommunity.org/assets/assetpacks.html (both downloaded on 2026-12-24) | MakeHuman assets: CC0 1.0 (public domain). The likeness, club crest, sponsor and maker's marks belong to their owners: **private use only, never publish**. |
| `_archives/` | The original zips, as downloaded on 2026-12-23. `Mocap_Pack_05_Soccer.zip` holds all 21 clips on three skeletons. | Same as above | Same as above |

The Quaternius folders keep the licence file that came with their pack. The Rohr pack has no licence file; its terms are on the Gumroad page. **Keep `animations/rohr_soccer/` and `_archives/` out of any public repository:** the Rohr licence forbids redistributing the pack. Both are listed in the project's `.gitignore`.

The marks on the kit (crest, sponsor, swoosh, lettering, sleeve badge) were redrawn by hand from reference photos. The head and hair were shaped to proportions measured on reference photos, and their textures are painted from scratch. No photo is in this repository, and none was used as a texture.

## Not downloaded: needs your own account

| Asset | Where | Licence | Why it is not here |
|---|---|---|---|
| Mixamo soccer and locomotion clips | https://www.mixamo.com | Royalty-free use in your own projects, commercial included. The raw files may not be redistributed. | Needs an Adobe login. |

## Rohr soccer clips (M3C)

- **Skeleton.** The Rokoko Default version is used. It is the original capture, Y-up, in a T-pose facing +Z, like the character. The UE5 version has a Z-up rest under a rotated root bone, which makes retargeting harder.
- **Import.** Each `.fbx.import` imports an AnimationLibrary (one clip, named `clip`), sampled at 60 fps and retargeted with `res://characters/rokoko_bone_map.tres`. The settings are the same as for UAL1. The import prints "surfaces.is_empty" errors, because of the pack's empty preview meshes; an animation-library import throws the meshes away.
- **Leftover tracks.** The Rokoko spine has four bones and the humanoid profile has three, so `Spine2` is unmapped, along with the finger metacarpals and the tip bones. Their tracks stay in the clips, so they have to be folded into `Spine` or stripped when loaded.
- **Kicks, measured on the character.** Contact (peak toe speed) is 0.36–0.58 m in front of the hips, with the plant foot about level with the hips:

  | Clip | Kicking foot | Contact | Peak toe speed | Approach speed |
  |---|---|---|---|---|
  | Side Foot Kick | right | 1.39 s | 5.4 m/s | 1.0 m/s |
  | Power Kick | left | 2.59 s | 11.9 m/s | 1.6 m/s |
  | Penalty Kick 01 | right | 6.58 s | 10.9 m/s | 2.4 m/s |
  | Penalty Kick 02 | right | 4.93 s | 10.9 m/s | 2.0 m/s |

- **Dribbles.** These are slow close-control dribbles (0.2–0.8 m/s) with turns. Dribble 03 touches the ball with alternate feet about every 0.45 s. There is no running dribble in the pack.

## Technical notes

- **Skeleton.** The base character and the animation library share one rig: 65 bones with Unreal-style names (`root`, `pelvis`, `spine_01`–`spine_03`, `neck_01`, `Head`, `thigh_l`, `calf_l`, `foot_l`, `ball_l` and so on). The hair is rigged to the same skeleton.
- **Rest poses.** They differ by up to 17°, at the neck, the clavicles and `spine_03`. Import both with a humanoid BoneMap and "Overwrite Axis" turned on, so the animations play correctly on the character.
- **Size.** The character is 1.82 m tall, with the pelvis at 0.95 m. That is real-world metres, the same scale as the game.
- **Root-motion speeds.** Walk is 1.0 m/s, jog 5.4 m/s and sprint 8.2 m/s. The game's jog is 5.2 m/s and its sprint 8.2 m/s.
- **Missing textures (fixed).** `Superhero_Male_FullBody.gltf` points at `T_Hair_1_Normal_png.png` and `T_Eye_Normal_png.png`, which were not in the pack. They are now copies of `T_Hair_1_Normal.png` and `T_Eye_Normal.png`.
- **File format.** Quaternius recommends glTF over FBX for its rigged characters, because of an FBX unit-scale bug.
