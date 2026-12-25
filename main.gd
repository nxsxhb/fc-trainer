extends Node3D
## M0 feel test: pitch, one player, ball, camera. Owns the simulation order:
## PadInput samples first (priority -100), then player, then ball, every physics tick.

const START := Vector3(0, 0, -20)

@export var tuning: MovementTuning

var player: TrainingPlayer
var ball: TrainingBall
var rig: CameraRig
var hud: DebugHud
var skill_panel: SkillPanel
var action_hud: ActionHud
var teammates: Array = []
var _prev_ball_z := 0.0
var _goal_reset := 0.0


func _ready() -> void:
	if tuning == null:
		tuning = MovementTuning.new()
	PitchBuilder.build(self)
	_lighting()

	ball = TrainingBall.new()
	ball.name = "Ball"
	ball.bounds = PitchBuilder.BOARDS
	add_child(ball)

	player = TrainingPlayer.new()
	player.name = "Player"
	player.tuning = tuning
	player.bounds = PitchBuilder.BOARDS.grow(-0.5)
	add_child(player)

	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.target = player
	rig.ball = ball
	add_child(rig)
	player.camera_rig = rig

	hud = DebugHud.new()
	hud.player = player
	hud.ball = ball
	hud.rig = rig
	add_child(hud)

	skill_panel = SkillPanel.new()
	skill_panel.player = player
	skill_panel.rig = rig
	add_child(skill_panel)

	# M2: pass targets. They receive, control and play the ball back.
	var spots := [["ST", Vector3(0, 0, -38)], ["LW", Vector3(-20, 0, -30)], ["RW", Vector3(20, 0, -30)]]
	for i in spots.size():
		var m := Teammate.new()
		m.setup(i + 1, spots[i][0], spots[i][1], tuning, player)
		add_child(m)
		teammates.append(m)
	player.kicks.teammates = teammates

	action_hud = ActionHud.new()
	action_hud.player = player
	add_child(action_hud)

	add_child(ControllerOverlay.new())
	add_child(ControlsPanel.new())

	_reset()


func _physics_process(dt: float) -> void:
	player.simulate(dt, ball)
	for m: Teammate in teammates:
		m.simulate(dt, ball)
	ball.simulate(dt)
	_goal_net(dt)
	_check_shot(dt)


## Ball inside the goal frame is caught by the net.
func _goal_net(dt: float) -> void:
	var b := ball.state
	if b.position.z < KickSystem.GOAL_LINE_Z and absf(b.position.x) < KickSystem.GOAL_HALF_WIDTH \
			and b.position.y < KickSystem.GOAL_HEIGHT:
		var k := exp(-6.0 * dt)
		b.velocity *= Vector3(k, 1.0, k)
		b.clear_spin()
		player.dribble.out_of_play(player.body.clock)  # a dead ball: not dribbled on
		if b.position.z < KickSystem.GOAL_LINE_Z - 1.9:
			b.position.z = KickSystem.GOAL_LINE_Z - 1.9
			b.velocity.z = 0.0


## Report where a shot went when it reaches the goal line.
func _check_shot(dt: float) -> void:
	var b := ball.state
	if _goal_reset > 0.0:
		_goal_reset -= dt
		if _goal_reset <= 0.0:
			_ball_to_player()
	if player.kicks.shot_in_flight:
		if b.position.z <= KickSystem.GOAL_LINE_Z and _prev_ball_z > KickSystem.GOAL_LINE_Z:
			player.kicks.shot_in_flight = false
			var r := BallPhysics.RADIUS
			if absf(b.position.x) < KickSystem.GOAL_HALF_WIDTH - r and b.position.y < KickSystem.GOAL_HEIGHT - r:
				action_hud.announce("GOAL!", true)
				_goal_reset = 2.0
			elif b.position.y >= KickSystem.GOAL_HEIGHT - r:
				action_hud.announce("Over the bar", false)
			else:
				action_hud.announce("Wide left" if b.position.x < 0.0 else "Wide right", false)
		elif b.holder != 0 or b.velocity.length() < 0.3:
			player.kicks.shot_in_flight = false
			action_hud.announce("Didn't reach the goal", false)
	_prev_ball_z = b.position.z


func _ball_to_player() -> void:
	ball.place(player.position + player.loco.facing * tuning.foot_offset)
	player.dribble.mode = DribbleController.Mode.SETTLED


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not k or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_R:
			_reset()
		KEY_C:
			rig.toggle_mode()
		KEY_F1:
			hud.visible = not hud.visible
		KEY_F2:
			Footballer.enabled = not Footballer.enabled
			player.set_rigged(Footballer.enabled)
			for m: Teammate in teammates:
				m.set_rigged(Footballer.enabled)
			action_hud.announce("Rigged characters" if Footballer.enabled else "Procedural characters (fallback)", true)
		KEY_F3:
			CloseControl.enabled = not CloseControl.enabled
			if not CloseControl.enabled:
				player.dribble.end_close_control(player.body.clock)
			action_hud.announce("Close control: mocap footwork" if CloseControl.enabled else "Close control off (run-cycle dribble)", true)
		KEY_F4:
			if GaspClip.available():
				GaitClock.gasp = not GaitClock.gasp
				get_tree().call_group(&"footballers", &"rebuild")
				player.dribble.retime()
				action_hud.announce("Run and sprint: GASP mocap" if GaitClock.gasp else "Run and sprint: old UAL clips (fallback)", true)
			else:
				action_hud.announce("The GASP run and sprint are not in the project", false)
		KEY_F5:
			if DragAction.available():
				DragAction.enabled = not DragAction.enabled
				action_hud.announce("Drag-back: sole drag and turn" if DragAction.enabled else "Drag-back off (effort-touch turn)", true)
			else:
				action_hud.announce("The drag-back clips are not in the project", false)
		KEY_F6:
			if HookAction.hook_available():
				HookAction.on = not HookAction.on
				action_hud.announce("Hook turn: brake, inside hook and pivot" if HookAction.on else "Hook turn off (effort-touch turn)", true)
			else:
				action_hud.announce("The hook turn clips are not in the project", false)
		KEY_1:
			player.skills.target_id = "roulette_right"
		KEY_2:
			player.skills.target_id = "roulette_left"
		KEY_P:
			player.skills.demo(player.body, ball.state, tuning)
		KEY_G:
			player.skills.toggle_frame_mode()
		KEY_H:
			skill_panel.toggle_learn()
		KEY_X:
			player.skills.reset_stats()
		KEY_ESCAPE:
			get_tree().quit()


func _reset() -> void:
	var facing := Vector3(0, 0, -1)
	player.place(START, facing)
	ball.place(START + facing * tuning.foot_offset)
	player.dribble.mode = DribbleController.Mode.SETTLED
	for m: Teammate in teammates:
		m.reset()
	_goal_reset = 0.0
	rig.snap()


func _lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.7, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
