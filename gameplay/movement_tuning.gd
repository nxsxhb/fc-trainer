class_name MovementTuning
extends Resource
## Every movement and dribbling feel number in one place.
## While the game runs from the editor, change these live via
## Remote tree > Main > (tuning) in the Inspector, or edit the defaults here.
## FC26 publishes no speeds or intervals, so these are tuned by feel.

@export_group("Speeds (m/s)")
@export var jog_speed := 5.2
@export var controlled_sprint_speed := 6.6
@export var sprint_speed := 8.2

@export_group("Acceleration (m/s²)")
## Below jog speed. FC26: early acceleration stage made more responsive.
@export var accel_low_speed := 16.0
## Jog speed up to sprint speed.
@export var accel_high_speed := 6.0
## Releasing the stick. FC26: deceleration made faster and snappier.
@export var decel := 22.0
## Stop ball (no LS + R2).
@export var stop_decel := 30.0

@export_group("Turning")
@export var turn_rate_slow := 900.0  ## deg/s when standing or slow
@export var turn_rate_fast := 260.0  ## deg/s at full sprint
## Turns sharper than this (deg) make the player brake while turning.
@export var sharp_turn_angle := 50.0
## Speed multiplier at a full 180° turn.
@export var sharp_turn_min_speed_factor := 0.3

@export_group("Dribbling")
## Steps from one touch to the next (each touch is made by a foot as it reaches
## the ball): at jog speed, on controlled sprint (R1), and at full sprint (R2).
## More steps = a longer knock that runs further ahead, and a longer wait before
## the ball can be steered again. Walking pace always touches every step.
@export var touch_steps_jog := 3
@export var touch_steps_controlled_sprint := 2
@export var touch_steps_sprint := 4
## Stick turned this far (deg) from where the last touch sent the ball: an effort
## touch, by the next foot to reach the ball.
@export var effort_touch_angle := 50.0
@export var effort_touch_cooldown := 0.18
## Further than this, possession is lost (m).
@export var lose_ball_distance := 3.0
## A loose ball within this distance is collected (m).
@export var collect_distance := 0.8
## Where the ball rests in front of the body when standing (m).
@export var foot_offset := 0.42
## Releasing the stick mid-dribble: how fast the player's soft touches take the
## pace off the ball (1/s; higher = shorter run-on). About 4 gives ~1.5 m from jog.
@export var release_ball_damping := 4.0
## How eagerly the player closes the gap to the ball while slowing (1/s).
@export var release_catch_gain := 3.0
