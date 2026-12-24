# FC26 Control Specification

Game version: **EA Sports FC 26** (not FC27).
Controller preset: **Classic** (FC26 default layout). The Alternate preset is not covered.
Gameplay preset context: FC26 has *Competitive* and *Authentic* presets. Online play uses Competitive, so the simulator tunes toward Competitive where they differ.

Scope: only the mechanics needed for prototype milestones M0–M2. Everything else waits until a milestone needs it.

## Confidence levels

| Level | Meaning |
|---|---|
| OFFICIAL | Stated in EA's FC26 Pitch Notes (source [EA]). |
| CORROBORATED | Two or more independent FC26 guides agree, and nothing official contradicts them. |
| SINGLE | Only one source lists it. Usable, but re-check before treating it as settled. |
| OPEN | Unknown or contradictory. Must be resolved before the milestone that needs it. |

Button names use PlayStation / Xbox. `RS` means right stick and `LS` means left stick. Arrows (↑ ↓ ← →) are stick directions.

---

## M0: Movement and ball carrying

| Mechanic | PlayStation | Xbox | Confidence | Notes |
|---|---|---|---|---|
| Move / jog dribble | LS | LS | CORROBORATED [FP][RS] | Jog dribble speed was increased in FC26 [EA]. |
| Sprint | Hold R2 + LS | Hold RT + LS | OFFICIAL [EA], CORROBORATED [FP][RS] | |
| Controlled Sprint | Hold R1 (+ LS) | Hold RB (+ LS) | CORROBORATED [FP][RS] | EA's notes do not mention it by name. |
| Stop ball | Release LS + press R2 | Release LS + press RT | CORROBORATED [FP][RS] | |
| Dynamic Dribbling | (no input; system behaviour) | | OFFICIAL [EA] | Touch interval differs between Competitive and Authentic. EA publishes no numbers. |
| Effort touches on sharp turns | (no input) | | OFFICIAL [EA] | Drastic dribble turns now trigger an effort-touch animation. |
| Movement is camera-relative | LS | LS | OPEN (convention) | Standard FC behaviour. No source states it; confirm while testing M0. |

Acceleration types (OFFICIAL [EA]), for reference only. M0 uses a single generic profile:

| Type | Requirement |
|---|---|
| Explosive | Agility ≥ 65, Agility − Strength ≥ 10, Acceleration ≥ 80, height ≤ 182 cm (male) |
| Lengthy | Strength ≥ 65, Strength − Agility ≥ 4, Acceleration ≥ 40, height ≥ 183 cm (male) |
| Controlled | Everyone else |

EA also states that the early stage of every acceleration type is more responsive, and deceleration is faster and snappier [EA].

Not used in M0: Explosive Sprint. EA lists it but gives no input [EA]. It appears to be a property of the player, not a button.

## M1: First skill move

| Mechanic | PlayStation | Xbox | Stars | Confidence |
|---|---|---|---|---|
| Roulette Right | RS rotate ↓ through ← | same | 3 | CORROBORATED [FP][PH] |
| Roulette Left | RS rotate ↓ through → | same | 3 | CORROBORATED [FP][PH] |
| Ball Roll Left / Right (reference) | Hold RS ← / → | same | 2 | CORROBORATED [FP][PH] |

**O1, working assumption: skill-move directions are relative to the player's facing.** No source says this outright. EA's own FC26 notes describe inputs in player-relative words ("Rotate RS Forward to Left", "Flick RS Back, Forward"), so the simulator reads ↑ as the player's forward and ↓ as their back. With the default camera and the player attacking up the screen, every possible reference frame gives the same input. When the player runs down the screen, the input is flipped: Roulette Right becomes ↑ then →.

To keep this predictable on a keyboard, the simulator does two things:

- **Snapping:** the player frame snaps to the nearest quarter of the screen (up, down, left or right). It only flips once the player's facing is more than 60° from the current quarter. This stops a diagonal run from putting the target directions between keys.
- **Locking:** the frame is locked when the stick leaves neutral and stays fixed for the whole gesture. Turning while you input cannot change what a direction means.

The G key switches to screen-relative directions, where ↑ is always up the screen, so you can compare the two against FC26. The practice diagram always shows the screen keys to press at that moment.

Simulator tolerances for Roulette. These are our own numbers, because FC's windows are unpublished. They are set on the strict side:

| Check | Value |
|---|---|
| Start | Within 30° of Back |
| End | Within 25° of Left (Roulette Right) or Right (Roulette Left) |
| Rotation | 75°–140°, in one direction, with at most 25° of wobble backwards |
| Time from Back to the end | ≤ 0.40 s |
| Recognition | Fires as soon as the quarter-circle completes, not on release |

Exit side: the simulator moves the player to their right for Roulette Right and to their left for Roulette Left. This is an assumption. Confirm it in FC26.

## M2: Passing and shooting

### Passing

| Mechanic | PlayStation | Xbox | Confidence | Notes |
|---|---|---|---|---|
| Ground pass | X | A | CORROBORATED [FP][RS] | FC26: straighter path with less contextual curve [EA]. Hold the button longer for more power. |
| Driven ground pass | R1 + X | RB + A | SINGLE [FP] | |
| Through ball | △ | Y | CORROBORATED [FP][RS] | FC26 adds Passing Lanes: aim at the gap between two opponents [EA]. |
| Lob pass | □ | X | CORROBORATED [FP][RS] | FC26: lobs are more driven when the path is unobstructed [EA]. |

### Shooting

| Mechanic | PlayStation | Xbox | Confidence | Notes |
|---|---|---|---|---|
| Shot | ◯ (hold for power) | B | CORROBORATED [FP][RS] | |
| Finesse shot | R1 + ◯ | RB + B | CORROBORATED [FP][RS] | |
| Chip shot | L1 + ◯ | LB + B | CORROBORATED [FP][RS] | Has no low-driven variant [EA]. |
| Low driven (lace) | ◯ (hold to power up), then ◯ again | B, then B | OFFICIAL [EA], CORROBORATED [FP][RS] | Replaces the old L1+R1 low-driven input. EA's text says "double-tap", but the input it lists is power up, then press again. |
| Low driven finesse | R1 + ◯ (hold), then ◯ | RB + B (hold), then B | OFFICIAL [EA] | |

Pass power and shot power are charged by how long the button is held. The guides agree on this, but nobody publishes the timing curve, so the simulator's curve will be an approximation.

### How the simulator implements M2

These are the simulator's own choices where FC26 publishes nothing:

- **Power:** linear, reaching full after 1.0 s of holding. Power is set when you release the button, or automatically at full power. Contact follows 0.12 s later for passes and 0.25 s later for shots.
- **Low driven:** a second ◯ press inside the 0.25 s shot wind-up converts the shot. This is EA's "hold to power up, then press again" input. Chip shots ignore the second press.
- **Direction:** the left stick at the moment you release; your facing if the stick is neutral.
- **Assisted passing:** a pass locks onto the teammate within 45° of the stick direction. With no teammate in that cone, the pass goes into space. Power still sets the pace and distance, so passes can be under-hit or over-hit.
- **Shot aim:** the stick's angle from the direction of the goal centre picks the spot. Straight at goal aims at the middle; 45° to either side aims just inside a post. This works with 8-way keys.
- **Momentum and accuracy:** sprinting adds pace to passes and shots, but also adds error. Kicking across your body adds error, and so does high shot power.
- **First-time kicks:** pressing before the ball arrives buffers the kick for up to 1 s.

Not implemented yet: power shot (L1 + R1 + ◯; this input currently plays a normal shot), precision pass and shot, lobbed through ball, driven lob, and the trivela PlayStyle restriction. There is no goalkeeper, and the posts and crossbar have no collision.

---

## Removed in FC26: do not train

| Mechanic | Old input | Source |
|---|---|---|
| Timed Finishing | Second shoot press timed on contact | OFFICIAL [EA]. EA's reason: it "didn't add meaningful skill depth and proved difficult to balance." |
| Agile Dribbling | L2 + R2 / LT + RT | OFFICIAL [EA]. The contextual version and the menu setting were removed as well. |

## Restricted by PlayStyle

| Mechanic | Input | Restriction |
|---|---|---|
| Trivela shot | L2 + ◯ / LT + B (low-driven form: hold, then press again) | Needs the GameChanger PlayStyle or PlayStyle+. Without it, the shot becomes a normal laces shot [EA]. |

## Deferred (outside the prototype; verify when a milestone needs them)

Precision shooting (EA describes the concept but gives no input), precision pass (R1 + △, [FP] only), lobbed through ball, driven lob, power shot, shield and protect ball, strafe dribble, jockey, contain, teammate contain, tackles, player switching, the five skill moves new in FC26, and the Simplified Skill Moves accessibility setting.

---

## Open questions

| ID | Question | Needed by | How to resolve |
|---|---|---|---|
| O1 | Are RS skill-move directions relative to the screen, the attacking direction or the player's facing? | M1 (working assumption in place) | Check FC26's in-game Skill Moves list or practice arena: perform a Roulette while running toward your own goal. If ↓→← still works, directions are player-relative. If you have to use ↑→← instead, they are screen-relative. |
| O2 | Is left-stick movement camera-relative with every camera? | M0 test | Confirm while testing the M0 camera. It matches long-standing FC behaviour. |
| O3 | Most competitive players use side-on cameras (Co-op / Tele Broadcast), not a camera behind the player. Which camera do you use in FC26? | M0 test | Your answer. M0 ships both an end-on camera and a side-on camera to switch between. |
| O4 | How long do pass and shot power take to charge? | M2 | Not published. Approximate it, then compare with feel in the real game. |

---

## Device bindings

The keyboard emulates the controller, and a real controller maps onto the same virtual inputs. Game logic only ever sees controller inputs. Both devices can be used at the same time.

| Virtual input | Keyboard | Xbox-style controller | PlayStation controller |
|---|---|---|---|
| LS (move) | W A S D | Left stick | Left stick |
| RS (skill moves) | Arrow keys, or hold the right mouse button and drag (experiment) | Right stick | Right stick |
| R2 (sprint) | Left Shift | RT | R2 |
| R1 (controlled sprint, and the modifier for driven pass and finesse shot) | E | RB | R1 |
| L1 (the modifier for chip shot) | Q | LB | L1 |
| ✕ (ground pass) | J | A | ✕ |
| ◯ (shoot) | K | B | ◯ |
| □ (lob pass) | L | X | □ |
| △ (through ball) | I | Y | △ |
| L2, L3, R3 | not bound | LT, left stick click, right stick click | L2, L3, R3 |

Keyboard bindings can be changed in `input/keyboard_adapter.gd`.

Controller buttons are matched by position, not by label. The bottom face button is always ✕, whatever is printed on it. L2, L3 and R3 are read from the controller but nothing uses them yet.

---

## Sources

- [EA] EA SPORTS FC 26 Pitch Notes: Gameplay Deep Dive. https://www.ea.com/games/ea-sports-fc/fc-26/news/pitch-notes-fc26-gameplay-deep-dive
- [FP] FIFPlay, FC 26 Controls (states the Classic preset). https://www.fifplay.com/fc-26-controls/ ; FC 26 Skill Moves. https://www.fifplay.com/fc-26-skill-moves/
- [RS] RealSport101, FC 26 Controls Guide. https://realsport101.com/article/fc-26-controls-guide-master-every-mechanic-in-the-game
- [PH] PlayHub, EA FC 26 Skill Moves Guide (dated 19 September 2025, before later patches). https://playhub.com/blog/ea-fc/ea-fc-26-skill-moves-guide-269807

Checked on 2026-12-22. Title updates can change behaviour. Re-check after a major FC26 title update.
