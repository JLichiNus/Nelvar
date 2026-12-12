extends "res://tests/support/enemy_test.gd"
## The Shield Bearer: a shot into the shield wears the shield, not the health, one from
## behind hurts; a broken shield lets hits through and grows back; touching the shield
## hurts, standing at its back does not; the trail shows 0.8 s before the slam, hurts the
## player on its locked line and not one who stepped aside, and its spikes stand 2.5 s;
## it stops short of a wall and does not strike between two walls; the side bash shoves
## and hurts (further on ice), not a player behind; a wave into the shield opens it;
## compression breaks a trail off and opens it; it dies.
## Run: godot --headless --path . --script tests/test_shield_bearer.gd

const BEARER_SCENE := preload("res://enemies/shield_bearer/shield_bearer.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const WAVE_SCENE := preload("res://attacks/wind_wave/wind_wave.tscn")
const State := NelvarShieldBearer.State


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_shield()
	await _check_broken()
	await _check_touch()
	await _check_trail()
	await _check_step_aside()
	await _check_room()
	await _check_bash()
	await _check_bash_both()
	await _check_wave()
	await _check_hold()
	await _check_death()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d shield bearer checks; art, shield, broken, touch, trail, step, room, bash, both ways, wave, hold, death." % _checks)


## A Bearer at `at` looking right that neither walks nor turns, its first trail far off.
func _add_bearer(at: Vector2) -> NelvarShieldBearer:
	var bearer := BEARER_SCENE.instantiate() as NelvarShieldBearer
	bearer.position = at
	_world.add_child(bearer)
	bearer._facing = 0.0
	bearer.turn_rate = 0.0
	bearer.walk_speed = 0.0
	bearer.patrol_speed = 0.0
	bearer._trail_cooldown_left = 100.0
	bearer._bash_cooldown_left = 100.0
	return bearer


## Solid rock over `rect` (the World layer).
func _rock(rect: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = NelvarObstacle.WORLD_LAYER
	body.position = rect.get_center()
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)


func _shoot(from: Vector2, at: Vector2) -> void:
	var shot := SHOT_SCENE.instantiate() as NelvarWindProjectile
	_world.add_child(shot)
	shot.launch(from, at - from)


func _check_art() -> void:
	_fresh_world()
	var bearer := _add_bearer(Vector2.ZERO)
	var seen := {}
	var empty := 0
	var count := 0
	for index in NelvarShieldBearer.SHIELD_DIRECTIONS:
		for pose in NelvarShieldBearer.Pose.values():
			var image := NelvarShieldBearerArt.paint_body(bearer, index, pose)
			empty += 1 if image.is_invisible() else 0
			seen[image.get_data()] = true
			count += 1
	for index in NelvarShieldBearer.SHIELD_DIRECTIONS:
		for stage in NelvarShieldBearerArt.STAGES:
			var image := NelvarShieldBearerArt.paint_shield(bearer, index, stage)
			empty += 1 if image.is_invisible() else 0
			seen[image.get_data()] = true
			count += 1
	_check(empty == 0 and seen.size() == count, "Art: %d empty, %d unique of %d" % [empty, seen.size(), count])


func _check_shield() -> void:
	_fresh_world()
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	_shoot(Vector2(200, -4), Vector2(0, -4))
	await _wait_frames(20)
	_check(bearer.health == bearer.max_health and bearer.shield_left() < bearer.shield_health,
		"A shot into the shield: health %.0f, shield %.0f" % [bearer.health, bearer.shield_left()])
	_shoot(Vector2(-200, -4), Vector2(0, -4))
	await _wait_frames(20)
	_check(bearer.health < bearer.max_health, "A shot from behind did not hurt")


func _check_broken() -> void:
	_fresh_world()
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	var front := Vector2(100, 0)
	for i in ceili(bearer.shield_health / 10.0):
		bearer.take_damage(10.0, front)
	var health := bearer.health
	bearer.take_damage(5.0, front)
	_check(bearer.is_bare() and bearer.health == health - 5.0, "A broken shield still took a hit from the front")
	await _fast_wait(bearer.bare_time + 0.1)
	health = bearer.health
	bearer.take_damage(5.0, front)
	_check(not bearer.is_bare() and bearer.health == health, "The shield did not grow back in %.0f s" % bearer.bare_time)


func _check_touch() -> void:
	_fresh_world()
	var player := _add_player(Vector2(-200, 0))
	var bearer := _add_bearer(Vector2.ZERO)
	await _place(player, Vector2(-38, 0))
	await _wait_frames(10)
	var behind := player.health
	await _place(player, Vector2(52, 0))
	await _wait_frames(4)
	_check(behind == player.max_health and player.health < behind,
		"Touch: behind %.0f, in front %.0f of %.0f" % [behind, player.health, player.max_health])
	bearer.queue_free()


## A Bearer at the origin raising a trail toward a player at (250, 0).
func _raising() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(250, 0))
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	bearer._start_raise()
	return [player, bearer]


func _check_trail() -> void:
	var made: Array = await _raising()
	var player: NelvarPlayer = made[0]
	var bearer: NelvarShieldBearer = made[1]
	var health := player.health
	await _wait_frames(int(bearer.raise_time * 60.0) - 3)
	_check(bearer.state() == State.RAISE and player.health == health and bearer.raising_trail().is_marked(),
		"The trail struck before %.1f s or showed no mark" % bearer.raise_time)
	await _wait_frames(30)
	var trail := bearer.last_trail()
	_check(trail != null and is_equal_approx(player.health, health - bearer.trail_damage),
		"The trail took %.0f health from the player on its line" % (health - player.health))
	if trail == null:
		return
	await _place(player, Vector2(250, 200))
	while is_instance_valid(trail) and trail.phase() == NelvarSpikeTrail.Phase.RUN:
		await physics_frame
	await _wait_frames(int(bearer.trail_life * 60.0) - 6)
	var standing := is_instance_valid(trail) and trail.is_standing()
	await _wait_frames(12)
	_check(standing and (not is_instance_valid(trail) or not trail.is_standing()),
		"The spikes did not stand %.1f s" % bearer.trail_life)


# After the lock a step aside is enough.
func _check_step_aside() -> void:
	var made: Array = await _raising()
	var player: NelvarPlayer = made[0]
	var bearer: NelvarShieldBearer = made[1]
	await _wait_frames(int((bearer.raise_time - bearer.aim_lock_time) * 60.0) + 2)
	await _place(player, Vector2(250, 60))
	var health := player.health
	await _wait_frames(40)
	_check(bearer.last_trail() != null and player.health == health, "A player who stepped aside after the lock was hit")


func _check_room() -> void:
	_fresh_world()
	_rock(Rect2(300, -200, 60, 400))
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	var length := bearer.trail_length(bearer.shield_point(), Vector2.RIGHT)
	var expected := 300.0 - bearer.shield_offset - bearer.trail_gap
	_check(absf(length - expected) < 2.0, "Before a wall the trail ran %.0f, not %.0f" % [length, expected])
	_fresh_world()
	_rock(Rect2(-100, -230, 700, 200))
	_rock(Rect2(-100, 30, 700, 200))
	_add_player(Vector2(250, 0))
	bearer = _add_bearer(Vector2.ZERO)
	bearer._trail_cooldown_left = 0.0
	await _wait_frames(30)
	_check(bearer.state() != State.RAISE and bearer.last_trail() == null, "It struck between two walls")


func _bash_case(at: Vector2, traction: float) -> Array:
	_fresh_world()
	var player := _add_player(at)
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	player.traction = traction
	bearer._bash_cooldown_left = 0.0
	var health := player.health
	var shoved := false
	for i in int(bearer.bash_windup * 60.0) + 6:
		await physics_frame
		shoved = shoved or player.is_shoved()
	await _wait_frames(60)
	return [shoved, health - player.health, player.global_position.distance_to(at)]


func _check_bash() -> void:
	var stone: Array = await _bash_case(Vector2(0, 50), 1.0)
	_check(stone[0] and is_equal_approx(stone[1], 6.0), "Bash at the side: shoved %s, %.0f damage" % [stone[0], stone[1]])
	var ice: Array = await _bash_case(Vector2(0, 50), 0.15)
	_check(ice[2] > stone[2] * 1.5, "On ice the bash carried %.0f, on stone %.0f" % [ice[2], stone[2]])
	var back: Array = await _bash_case(Vector2(-50, 0), 1.0)
	_check(not back[0] and back[1] == 0.0, "A player behind was bashed")


## On a late map the bash sweeps both sides: a player who slips to the other side in its
## windup is shoved all the same, and then it stands open.
func _check_bash_both() -> void:
	_fresh_world()
	var player := _add_player(Vector2(0, 50))
	var bearer := _add_bearer(Vector2.ZERO)
	bearer.location_number = 3
	await _wait_frames(2)
	bearer._bash_cooldown_left = 0.0
	await _wait_frames(3)
	var winding := bearer.state() == State.BASH_WINDUP
	player.global_position = Vector2(0, -50)
	var shoved := false
	for i in int(bearer.both_windup * 60.0) + 6:
		await physics_frame
		shoved = shoved or player.is_shoved()
	_check(winding and shoved and bearer.state() == State.OPEN,
		"Late bash: winding %s, the other side shoved %s, then %s" % [winding, shoved, bearer.state()])


func _check_wave() -> void:
	_fresh_world()
	var player := _add_player(Vector2(160, 0))
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	var wave := WAVE_SCENE.instantiate() as NelvarWindWave
	_world.add_child(wave)
	wave.cast_from = player.global_position
	wave.launch(Vector2(120, 0), Vector2.LEFT)
	await _wait_frames(30)
	var health := bearer.health
	_check(health == bearer.max_health and bearer.state() == State.OPEN, "A wave into the shield: health %.0f, state %d"
		% [health, bearer.state()])
	_shoot(Vector2(200, -4), bearer.global_position + Vector2(0, -4))
	await _wait_frames(15)
	_check(bearer.health < health, "Open, a shot from the front did not hurt")


func _check_hold() -> void:
	var made: Array = await _raising()
	var bearer: NelvarShieldBearer = made[1]
	await _wait_frames(15)
	var trail := bearer.raising_trail()
	bearer.apply_hold(0.5)
	await _wait_frames(2)
	_check(not is_instance_valid(trail) and bearer.raising_trail() == null, "Compression did not break the trail off")
	await _wait_frames(32)
	var health := bearer.health
	bearer.take_damage(5.0, bearer.global_position + Vector2(100, 0))
	_check(bearer.health == health - 5.0, "After compression a hit from the front did not hurt")


func _check_death() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var bearer := _add_bearer(Vector2.ZERO)
	await _wait_frames(2)
	var kills := player.level_kills
	bearer.take_damage(bearer.max_health)
	_check(not bearer.is_in_group(&"enemies") and player.level_kills == kills + 1,
		"A dead Shield Bearer stays an enemy or is not counted")
	await _wait_frames(int(bearer.death_duration * 60.0) + 10)
	_check(not is_instance_valid(bearer), "A dead Shield Bearer was not freed")
