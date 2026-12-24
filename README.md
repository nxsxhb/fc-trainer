# FC Trainer

A training simulator for EA Sports FC 26 mechanics, built with Godot 4.8 and GDScript.
The control reference is in [docs/controls-spec.md](docs/controls-spec.md).

## Run

Open the folder in the Godot 4.8 editor and press F5, or run from a terminal:

```
godot --path .
```

## Test

The tests run headless and need nothing besides Godot:

```
godot --headless --path . --import
godot --headless --path . -s tests/run_tests.gd
```

The exit code is 0 when every test passes.

## Layout

| Folder | Contents |
|---|---|
| `input/` | `VirtualPad` (a controller-shaped input snapshot), the keyboard, mouse and controller adapters, the controller mapping wizard, and the `PadInput` autoload. Gameplay code reads only `VirtualPad`. |
| `gameplay/` | Pure logic that runs without nodes: `Locomotion`, `BallPhysics`, `DribbleController`, `PlayerStep`. Also the node wrappers `TrainingPlayer` and `TrainingBall`, and `MovementTuning`, which holds every feel number. |
| `characters/` | `Footballer`, the rigged character used by the player and the teammates: the Quaternius model, a kit painted on by `kit.gdshader`, and the idle, walk, jog and sprint animation blend. Also the character and animation preview scenes. F2 switches back to the old procedural bodies. |
| `assets/` | Third-party character and animation files, with licences, in `assets/README.md`. |
| `camera/` | `CameraRig` with two presets: end-on (behind the player) and side-on (broadcast view). |
| `world/` | Builds the pitch in code. |
| `ui/` | Debug HUD. |
| `tests/` | Headless test runner and test suites. |

## Controls

| Action | Keys |
|---|---|
| Move (left stick) | W A S D |
| Right stick (skill moves) | Arrow keys, or hold the right mouse button and drag |
| Ground pass / driven pass | J / E+J |
| Through ball / lob pass | I / L |
| Shot / finesse / chip | K / E+K / Q+K |
| Low driven shot | Hold K, release, then press K again quickly |
| Switch direction mode for skill moves | G |
| Practice target: Roulette Right or Left | 1 or 2 |
| Demo the target move | P |
| Show or hide the Learn text | H |
| Reset practice stats | X |
| Sprint (R2) | Shift |
| Controlled sprint (R1) | E |
| Stop the ball | Release W A S D, then tap Shift |
| Switch camera | C |
| Reset position | R |
| Show or hide the HUD | F1 |
| Switch between the rigged characters and the old procedural ones | F2 |

## Controller

XInput and DirectInput controllers both work. They can be plugged in or unplugged while the game runs. The layout is FC26 Classic: left stick moves, right stick does skill moves, RT sprints, RB is controlled sprint and the R1 modifier, and LB is the L1 modifier. The face buttons go A ground pass, B shoot, X lob and Y through ball (✕ ◯ □ △ on PlayStation pads). The full table is in `docs/controls-spec.md` under "Device bindings".

- **Switching devices.** Keyboard, mouse and controller work together. Whichever one you used last sets the button prompts on screen. The top of the screen shows the active device.
- **Unrecognised controller.** A DirectInput pad that Godot does not know gets a guessed layout, and the top line says so. Press F8 and follow the prompts to map it. Backspace skips a button your pad does not have, and F8 again cancels. The mapping is saved per controller model in `controller_maps.cfg`. F8 also works on a recognised controller, if any button turns out to be wrong.
- **Deadzones.** These are set in `controller.cfg` and apply within a second of saving, with no restart. If a stick drifts, F1 shows its raw values at rest. Set the deadzone a little above them.

Both files are in `%APPDATA%\Godot\app_userdata\FC Trainer\`.

| Key | Controller action |
|---|---|
| F8 | Map the controller's buttons (start or cancel) |
| Backspace | Skip the current step while mapping |
