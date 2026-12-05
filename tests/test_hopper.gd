extends "res://tests/support/enemy_test.gd"
## The Hopper: it idles, winds up and jumps a random way along an arc over its shrinking
## shadow, airborne (off the hazards' list) the whole way; it asks the ground about the
## landing and the middle of a jump and stays put unless both are safe; it slides on
## after a landing on ice, bounces off walls and brinks, hurts a player it touches,
## takes the wave's hit and push, lands at once and freezes under compression, grows in
## when spawned, and dies (counted, its collider off, frozen mid-jump, freed).
## Run: godot --headless --path . --script tests/test_hopper.gd

const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const WAVE_SCENE := preload("res://attacks/wind_wave/wind_wave.tscn")
## Idle time of the hoppers that should jump soon: a few jumps in a few seconds.
const IDLE := 0.3
## Idle time of the hoppers that should not jump during a check.
const NEVER := 100.0


## Ground whose safe landings are a rule of the test; counts the questions asked.
class RuleGround extends NelvarGround:
	var rule: Callable
	var grip := 1.0
	var asked := 0

	func _init(safe: Callable, grip_here: float = 1.0) -> void:
		rule = safe
		grip = grip_here

	func fall_at(_point: Vector2) -> int:
		return NO_DROP

	func is_safe_landing(point: Vector2) -> bool:
		asked += 1
		return rule.call(point)

	func can_spawn_at(_point: Vector2, _radius: float) -> bool:
		return true

	func grip_at(_point: Vector2) -> float:
		return grip


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Jump directions and lengths are random: the same every run.
	seed(20261201)
	await _check_art()
	await _check_jump_cycle()
	await _check_unsafe_ground()
	await _check_half_plane()
	await _check_ice()
	await _check_walls()
	await _check_contact()
	await _check_wave()
	await _check_hold()
	await _check_spawn()
	await _check_death()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d hopper checks; art, jumps, unsafe ground, ice, walls, contact, wave, hold, spawn, death." % _checks)


func _add_hopper(at: Vector2, idle: float = IDLE, ground: NelvarGround = null) -> NelvarHopper:
	var hopper := HOPPER_SCENE.instantiate() as NelvarHopper
	hopper.idle_time_min = idle
	hopper.idle_time_max = idle
	hopper.ground = ground
	hopper.position = at
	_world.add_child(hopper)
	return hopper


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


func _jumping(hopper: NelvarHopper) -> bool:
	return hopper._state == NelvarHopper.State.JUMPING


## Waits up to `limit` frames for the hopper to take off; false if it never did.
func _wait_takeoff(hopper: NelvarHopper, limit: int = 120) -> bool:
	for _i in limit:
		if _jumping(hopper):
			return true
		await physics_frame
	return _jumping(hopper)


## Steps `count` frames and notes every jump of `hopper`: where it took off and landed,
## its frames in the air and idle before it, its peak, its smallest shadow, its squash
## just before take-off, whether it was ever taken for grounded in the air, and how far
## it moved on the ground after landing (`slide`). "min_x": the leftmost point reached.
func _watch(hopper: NelvarHopper, count: int) -> Dictionary:
	var jumps: Array[Dictionary] = []
	var min_x := hopper.global_position.x
	var was_jumping := _jumping(hopper)
	var idle_frames := 0
	for _i in count:
		var before := hopper.global_position
		var squash := hopper.visual.scale
		await physics_frame
		var now := hopper.global_position
		min_x = minf(min_x, now.x)
		var jumping := _jumping(hopper)
		if jumping and not was_jumping:
			jumps.append({
				"from": before, "to": before, "air": 0, "idle": idle_frames, "peak": 0.0,
				"shadow": 1.0, "squash": squash, "grounded": false, "slide": Vector2.ZERO,
			})
		if not jumps.is_empty():
			var jump: Dictionary = jumps.back()
			if jumping:
				jump.air += 1
				jump.peak = maxf(jump.peak, -hopper.visual.position.y)
				jump.shadow = minf(jump.shadow, hopper.shadow.scale.x)
				if not hopper.is_airborne() or NelvarEnemy.on_ground(self).has(hopper):
					jump.grounded = true
			elif was_jumping:
				jump.to = now
			else:
				jump.slide += now - before
		idle_frames = 0 if jumping else idle_frames + 1
		was_jumping = jumping
	# A jump still in the air at the end has not landed: left out.
	if not jumps.is_empty() and _jumping(hopper):
		jumps.pop_back()
	return {"jumps": jumps, "min_x": min_x}


func _check_art() -> void:
	_fresh_world()
	var hopper := _add_hopper(Vector2.ZERO, NEVER)
	var other := _add_hopper(Vector2(200, 0), NEVER)
	await _wait_frames(1)
	_check(not hopper.body.texture.get_image().is_invisible(), "Hopper body is empty")
	_check(not hopper.shadow_sprite.texture.get_image().is_invisible(), "Hopper shadow is empty")
	_check(hopper.body.texture == other.body.texture, "Two hoppers painted their body twice")


func _check_jump_cycle() -> void:
	_fresh_world()
	var hopper := _add_hopper(Vector2.ZERO)
	var seen := await _watch(hopper, 240)
	var jumps: Array = seen.jumps
	_check(jumps.size() >= 4, "Only %d jumps in 4 s at idle %s s" % [jumps.size(), IDLE])
	if jumps.is_empty():
		return
	var bad_length := 0
	var bad_air := 0
	var bad_idle := 0
	var bad_squash := 0
	var bad_arc := 0
	var grounded := 0
	var moved_idle := 0
	var opposite := false
	var first: Vector2 = (jumps[0].to - jumps[0].from).normalized()
	for jump: Dictionary in jumps:
		var length: float = jump.from.distance_to(jump.to)
		if length < hopper.jump_distance_min * 0.95 or length > hopper.jump_distance_max * 1.05:
			bad_length += 1
		if absi(jump.air - roundi(hopper.jump_duration * 60.0)) > 2:
			bad_air += 1
		# The first jump's idle began before the watch.
		if jump != jumps[0] and absi(jump.idle - roundi(IDLE * 60.0)) > 2:
			bad_idle += 1
		if jump.squash.x < 1.1 or jump.squash.y > 0.9:
			bad_squash += 1
		if jump.peak < hopper.jump_height * 0.95 or jump.shadow > hopper.jump_shadow_scale + 0.02:
			bad_arc += 1
		if jump.grounded:
			grounded += 1
		if jump.slide.length() > 0.01:
			moved_idle += 1
		if (jump.to - jump.from).normalized().dot(first) < 0.0:
			opposite = true
	_check(bad_length == 0, "%d jumps out of %d..%d px" % [bad_length, hopper.jump_distance_min, hopper.jump_distance_max])
	_check(bad_air == 0, "%d jumps not %s s in the air" % [bad_air, hopper.jump_duration])
	_check(bad_idle == 0, "%d idles between jumps not %s s" % [bad_idle, IDLE])
	_check(bad_squash == 0, "%d jumps without the windup squash" % bad_squash)
	_check(bad_arc == 0, "%d jumps without the arc or the shrinking shadow" % bad_arc)
	_check(grounded == 0, "%d jumps counted on the ground mid-air" % grounded)
	_check(moved_idle == 0, "Moved on firm ground after %d landings" % moved_idle)
	_check(opposite, "Every jump went the same way")
	# Back on the ground between jumps, the hazards reach it again.
	while _jumping(hopper):
		await physics_frame
	_check(NelvarEnemy.on_ground(self).has(hopper), "An idle hopper is not on the ground")


## Nowhere safe, landings refused, middles refused: it winds up, asks and stays put.
func _check_unsafe_ground() -> void:
	var cases := {
		"nowhere safe": func(_point: Vector2) -> bool: return false,
		# Landings are 120..200 px off, middles 60..100: the rule tells them apart.
		"landing unsafe": func(point: Vector2) -> bool: return point.length() < 110.0,
		"middle unsafe": func(point: Vector2) -> bool: return point.length() >= 110.0,
	}
	for name: String in cases:
		_fresh_world()
		var ground := RuleGround.new(cases[name])
		var hopper := _add_hopper(Vector2.ZERO, IDLE, ground)
		var seen := await _watch(hopper, 60)
		_check(ground.asked > 0 and seen.jumps.is_empty() and not _jumping(hopper)
			and hopper.global_position.length() < 0.01,
			"%s: %d jumps after %d questions" % [name, seen.jumps.size(), ground.asked])


## Safe only east of x = 0: it finds a safe way every time and never crosses.
func _check_half_plane() -> void:
	_fresh_world()
	var ground := RuleGround.new(func(point: Vector2) -> bool: return point.x >= 0.0)
	var hopper := _add_hopper(Vector2.ZERO, IDLE, ground)
	var seen := await _watch(hopper, 150)
	_check(seen.jumps.size() >= 2 and seen.min_x >= -0.01,
		"East-only ground: %d jumps, reached x = %.1f" % [seen.jumps.size(), seen.min_x])


## On ice (grip 0.2) a landing slides on the way it jumped.
func _check_ice() -> void:
	_fresh_world()
	var ground := RuleGround.new(func(_point: Vector2) -> bool: return true, 0.2)
	var hopper := _add_hopper(Vector2.ZERO, IDLE, ground)
	var seen := await _watch(hopper, 100)
	var bad := 0
	for jump: Dictionary in seen.jumps:
		var way: Vector2 = (jump.to - jump.from).normalized()
		if jump.slide.length() < 5.0 or jump.slide.normalized().dot(way) < 0.95:
			bad += 1
	_check(not seen.jumps.is_empty() and bad == 0,
		"Ice: %d of %d landings did not slide on" % [bad, seen.jumps.size()])


## A jump into a wall or a brink (EDGE_LAYER) bounces back off it.
func _check_walls() -> void:
	for layer in [1, NelvarGround.EDGE_LAYER]:
		_fresh_world()
		_add_wall(Vector2(100, 0), Vector2(20, 400), layer)
		var hopper := _add_hopper(Vector2.ZERO, NEVER)
		await _wait_frames(2)
		hopper._start_jump()
		hopper._jump_velocity = Vector2.RIGHT * hopper.jump_distance_max / hopper.jump_duration
		var max_x := 0.0
		for _i in 20:
			await physics_frame
			max_x = maxf(max_x, hopper.global_position.x)
		_check(max_x < 90.0 - 19.0, "Jumped into the wall on layer %d (x = %.1f)" % [layer, max_x])
		_check(hopper._jump_velocity.x < 0.0, "Did not bounce off the wall on layer %d" % layer)


## A sitting hopper is harmless to touch; in a jump (its attack) it hurts by its
## jump_damage, once per invulnerability.
func _check_contact() -> void:
	_fresh_world()
	var hopper := _add_hopper(Vector2.ZERO, NEVER)
	# Jumps in place: it stays under the player.
	hopper.jump_distance_min = 1.0
	hopper.jump_distance_max = 1.0
	# The hurtbox is 16 px over the player's feet.
	var player := _add_player(Vector2(0, 16))
	var health := player.health
	await _wait_frames(10)
	_check(is_equal_approx(player.health, health), "Touching a sitting hopper took %s" % (health - player.health))
	hopper._start_jump()
	await _wait_frames(4)
	_check(is_equal_approx(health - player.health, hopper.jump_damage),
		"A jumping hopper took %s, not %s" % [health - player.health, hopper.jump_damage])
	await _wait_frames(40)
	_check(hopper.contact_damage == 0.0, "A hopper hurts after it landed")


## The RMB wave hits a hopper for its damage and pushes it the way it goes.
func _check_wave() -> void:
	_fresh_world()
	var hopper := _add_hopper(Vector2.ZERO, NEVER)
	await _wait_frames(2)
	var wave := WAVE_SCENE.instantiate() as NelvarWindWave
	_world.add_child(wave)
	wave.launch(Vector2(-60, 0), Vector2.RIGHT)
	var damage := wave.damage
	await _wait_frames(40)
	_check(is_equal_approx(hopper.health, hopper.max_health - damage),
		"The wave took %s, not %s" % [hopper.max_health - hopper.health, damage])
	_check(hopper.global_position.x > 40.0 and absf(hopper.global_position.y) < 5.0,
		"The wave pushed the hopper to %s" % hopper.global_position)


## Compression mid-air: it lands at once, stays put (no jump, no push) and jumps again after.
func _check_hold() -> void:
	_fresh_world()
	var hopper := _add_hopper(Vector2.ZERO)
	var took_off := await _wait_takeoff(hopper)
	await _wait_frames(5)
	hopper.apply_hold(1.0)
	_check(took_off and not hopper.is_airborne() and hopper.visual.position == Vector2.ZERO,
		"Compression did not bring the hopper down")
	hopper.apply_knockback(Vector2.RIGHT * 600.0)
	var at := hopper.global_position
	var jumped := false
	for _i in 50:
		await physics_frame
		jumped = jumped or _jumping(hopper)
	_check(not jumped and hopper.global_position.distance_to(at) < 0.01, "A held hopper moved")
	_check(await _wait_takeoff(hopper, 60), "Did not jump again after the hold")


func _check_spawn() -> void:
	_fresh_world()
	var hopper := _add_hopper(Vector2.ZERO, NEVER)
	await _wait_frames(2)
	hopper.play_spawn_animation(0.3)
	var start := hopper.visual.scale
	await _wait_frames(30)
	_check(start.length() < 0.01 and hopper.visual.scale.is_equal_approx(Vector2.ONE),
		"Spawn grew from %s to %s" % [start, hopper.visual.scale])


func _check_death() -> void:
	_fresh_world()
	var player := _add_player(Vector2(600, 0))
	var hopper := _add_hopper(Vector2.ZERO)
	await _wait_frames(2)
	var kills := player.level_kills
	hopper.take_damage(10.0)
	_check(hopper.health == hopper.max_health - 10.0 and not hopper.is_dead()
		and hopper.visual.modulate != Color.WHITE, "A hit did not hurt and flash the hopper")
	await _wait_takeoff(hopper)
	await _wait_frames(5)
	hopper.take_damage(hopper.max_health)
	var at := hopper.global_position
	_check(hopper.is_dead() and not hopper.is_in_group(&"enemies") and not hopper.is_airborne(),
		"A dead hopper stays an enemy")
	_check(player.level_kills == kills + 1, "The kill was not counted")
	await _wait_frames(2)
	_check(hopper.collision_shape.disabled, "A dead hopper keeps its collider")
	_check(hopper.global_position == at, "A hopper killed mid-jump flew on")
	await _wait_frames(roundi(hopper.death_duration * 60.0) + 10)
	_check(not is_instance_valid(hopper), "A dead hopper was not freed")
	var faller := _add_hopper(Vector2.ZERO, NEVER)
	await _wait_frames(2)
	faller.fall()
	_check(faller.is_dead(), "A fall did not kill the hopper")
