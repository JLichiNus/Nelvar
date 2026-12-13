extends "res://tests/support/enemy_test.gd"
## The Runner: it chases the player, winds up and dashes when the way is clear,
## hurts more in a dash, skids and recovers after a miss, is stunned by a trunk
## or by a wave that catches it winding up, loses its dash to compression, gets
## round a wall when chasing and dies.
## Run: godot --headless --path . --script tests/test_runner.gd

const RUNNER_SCENE := preload("res://enemies/runner/runner.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_chase()
	await _check_dash()
	await _check_dash_chain(false, false)
	await _check_dash_chain(true, false)
	await _check_dash_chain(true, true)
	await _check_no_dash_through_wall()
	await _check_bonk()
	await _check_edge()
	await _check_wave_knocks_down()
	await _check_hold()
	await _check_death()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d runner checks; art, chase, dash, double dash, skid, wall, bonk, edge, wave, hold, death." % _checks)


func _add_runner(at: Vector2, first_delay: float = 0.05, tempered: bool = false) -> NelvarRunner:
	var runner := RUNNER_SCENE.instantiate() as NelvarRunner
	runner.first_delay = Vector2(first_delay, first_delay)
	runner.tempered = tempered
	runner.position = at
	_world.add_child(runner)
	return runner


func _add_wall(at: Vector2, size: Vector2, layer: int = 1) -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = layer
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	wall.add_child(shape)
	wall.position = at
	_world.add_child(wall)


func _check_art() -> void:
	_fresh_world()
	var runner := _add_runner(Vector2.ZERO)
	for pose in NelvarRunner.Pose.values():
		_check(not NelvarRunnerArt.paint_legs(runner, pose).is_invisible(), "Legs of pose %d are empty" % pose)
	var seen := {}
	for variant in 4:
		for eye in NelvarRunner.Eye.values():
			var image := NelvarRunnerArt.paint_body(runner, variant, eye)
			_check(not image.is_invisible(), "Body %d/%d is empty" % [variant, eye])
			seen[image.get_data()] = true
	_check(seen.size() == 16, "Body variants repeat: %d unique" % seen.size())
	var tempered_runner := _add_runner(Vector2.ZERO, 0.05, true)
	_check(tempered_runner.body.texture.get_image().get_data() != runner.body.texture.get_image().get_data(),
		"The tempered Runner looks like a normal Runner")
	var other_tempered := _add_runner(Vector2.ZERO, 0.05, true)
	_check(other_tempered.body.texture == tempered_runner.body.texture,
		"Tempered Runners do not share their body texture")


func _check_chase() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var runner := _add_runner(Vector2.ZERO, 30.0)
	await _wait_frames(2)
	var start := runner._ground().distance_to(player.global_position)
	await _wait_frames(90)
	var now := runner._ground().distance_to(player.global_position)
	_check(now < start - 250.0, "Runner did not close in: %d -> %d" % [start, now])
	_check(runner._state == NelvarRunner.State.CHASE, "Runner left the chase without a dash")


func _check_dash() -> void:
	_fresh_world()
	var player := _add_player(Vector2(300, 0))
	var runner := _add_runner(Vector2(0, -runner_feet()))
	await _wait_frames(12)
	_check(runner._state == NelvarRunner.State.WINDUP, "No windup at dash range (state %d)" % runner._state)
	var dir := runner._dash_dir
	_check(dir.dot((player.global_position - runner._ground()).normalized()) > 0.95, "Windup not aimed at the player")
	await _wait_frames(int(runner.windup_duration * 60.0) + 2)
	_check(runner._state == NelvarRunner.State.DASH, "No dash after the windup")
	_check(runner.contact_damage == runner.dash_contact_damage, "A dash does not hurt more")
	var from := runner.global_position
	await _wait_frames(int(runner.dash_duration * 60.0) + 2)
	var travelled := runner.global_position.distance_to(from)
	_check(travelled > runner.dash_speed * runner.dash_duration * 0.8, "Dash covered only %d" % travelled)
	_check(runner._state == NelvarRunner.State.SKID, "No skid after a dash")
	await _wait_frames(int((runner.skid_duration + runner.recover_duration) * 60.0) + 4)
	_check(runner._state == NelvarRunner.State.CHASE, "Did not recover into the chase")
	_check(runner.contact_damage == runner.walk_contact_damage, "Contact damage stayed high")


func runner_feet() -> float:
	return (NelvarRunner.GROUND_ROW + 0.5 - NelvarRunner.ORIGIN.y) * 3.0


## Step off the locked first dash's path while leaving a target for the follow-up.
func _check_dash_chain(tempered: bool, bonk: bool) -> void:
	_fresh_world()
	var player := _add_player(Vector2(300, 0))
	var runner := _add_runner(Vector2(0, -runner_feet()), 0.05, tempered)
	var previous := NelvarRunner.State.CHASE
	var dashes := 0
	var second_windup_frames := 0
	var first_dir := Vector2.ZERO
	var second_from := Vector2.ZERO
	var skidded := false
	var stunned := false
	var finished := false
	for frame in Engine.physics_ticks_per_second * 4:
		await physics_frame
		var state := runner._state
		if state == NelvarRunner.State.WINDUP and dashes == 1:
			if previous == NelvarRunner.State.DASH:
				second_from = runner._ground()
			second_windup_frames += 1
		if state == NelvarRunner.State.DASH and previous != state:
			dashes += 1
			if dashes == 1:
				first_dir = runner._dash_dir
				if bonk:
					_add_wall(runner.global_position + first_dir * 120.0, Vector2(20, 100))
				player.global_position = runner._ground() + Vector2(70 if bonk else 240, 240)
			elif dashes == 2:
				var to_player := (player.global_position - runner._ground()).normalized()
				_check(runner._dash_dir.dot(to_player) > 0.95 and runner._dash_dir.dot(first_dir) < 0.5,
					"The second dash did not re-aim at the player")
				_check(runner._ground().distance_to(second_from) <= runner.dash_speed / Engine.physics_ticks_per_second + 0.01,
					"The Runner moved during the second windup")
		skidded = skidded or state == NelvarRunner.State.SKID
		stunned = stunned or state == NelvarRunner.State.STUNNED
		if dashes > 0 and state == NelvarRunner.State.CHASE:
			finished = true
			break
		previous = state
	var follow_up := tempered and not bonk
	_check(finished, "The dash sequence did not return to the chase")
	_check(dashes == (2 if follow_up else 1),
		"Unexpected dash count %d (tempered %s, bonk %s)" % [dashes, tempered, bonk])
	_check(skidded == not bonk and stunned == bonk, "The dash sequence ended with the wrong recovery")
	if follow_up:
		_check(float(second_windup_frames) / Engine.physics_ticks_per_second >= 0.35,
			"The second windup lasted fewer than 0.35 seconds")
	else:
		_check(second_windup_frames == 0, "A single dash started a second windup")


func _check_no_dash_through_wall() -> void:
	_fresh_world()
	_add_player(Vector2(300, 0))
	_add_wall(Vector2(150, 0), Vector2(20, 400))
	var runner := _add_runner(Vector2(0, -runner_feet()))
	await _wait_frames(20)
	_check(runner._state != NelvarRunner.State.WINDUP and runner._state != NelvarRunner.State.DASH,
		"Wound up to dash through a wall")


func _check_bonk() -> void:
	_fresh_world()
	_add_wall(Vector2(120, 0), Vector2(20, 200))
	var runner := _add_runner(Vector2.ZERO, 30.0)
	await _wait_frames(2)
	runner._dash_dir = Vector2.RIGHT
	runner._start_dash()
	await _wait_frames(20)
	_check(runner.is_stunned(), "Running into a wall did not stun")
	_check(runner.contact_damage == 0.0, "A stunned Runner still hurts")
	_check(runner.global_position.x < 120.0, "Ran through the wall")


# The brink of an island on the air map: walking, the Runner stays behind it; a dash
# carries it past (no bonk), and a fall into the sky kills it.
func _check_edge() -> void:
	_fresh_world()
	_add_wall(Vector2(120, 0), Vector2(20, 200), NelvarWorldData.EDGE_LAYER)
	var runner := _add_runner(Vector2.ZERO, 30.0)
	await _wait_frames(2)
	var walk_blocked := runner.test_move(runner.global_transform, Vector2.RIGHT * 200.0)
	runner._dash_dir = Vector2.RIGHT
	runner._start_dash()
	await _wait_frames(20)
	_check(walk_blocked and runner.global_position.x > 120.0 and not runner.is_stunned(),
		"Edge: walk blocked %s, dash x %.0f, stunned %s" % [walk_blocked,
			runner.global_position.x, runner.is_stunned()])
	runner.fall()
	_check(runner.is_dead() and runner._fell, "A fall into the sky did not kill the Runner")


func _check_wave_knocks_down() -> void:
	_fresh_world()
	_add_player(Vector2(300, 0))
	var runner := _add_runner(Vector2(0, -runner_feet()))
	await _wait_frames(12)
	_check(runner._state == NelvarRunner.State.WINDUP, "Not winding up for the wave check")
	runner.apply_knockback(Vector2.LEFT * 550.0)
	_check(runner.is_stunned(), "A wave did not knock the Runner down")
	await _wait_frames(int(runner.windup_duration * 60.0) + 4)
	_check(runner._state != NelvarRunner.State.DASH, "Dashed after being knocked down")


func _check_hold() -> void:
	_fresh_world()
	_add_player(Vector2(300, 0))
	var runner := _add_runner(Vector2(0, -runner_feet()))
	await _wait_frames(12)
	runner.apply_hold(1.0)
	var at := runner.global_position
	await _wait_frames(40)
	_check(runner.global_position.distance_to(at) < 1.0, "A held Runner moved")
	_check(runner._state != NelvarRunner.State.DASH, "A held Runner dashed")


func _check_death() -> void:
	_fresh_world()
	var runner := _add_runner(Vector2.ZERO, 30.0)
	await _wait_frames(2)
	runner.take_damage(runner.max_health)
	_check(not runner.is_in_group(&"enemies"), "A dead Runner stays an enemy")
	await _wait_frames(int(runner.death_duration * 60.0) + 10)
	_check(not is_instance_valid(runner), "A dead Runner was not freed")

