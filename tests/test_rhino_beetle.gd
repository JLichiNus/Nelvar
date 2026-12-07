extends "res://tests/support/enemy_test.gd"
## The Rhino Beetle, the thicket's mini-boss: its art (every pose and direction paints, each
## different), its health growing with the map's number, the armour (×0.2 from the front,
## whole from behind, a shot into its rear lands), the second phase at half health (a roar,
## 5 pebbles); the toss (the marks show long before the blow, the player on a locked mark
## is hurt, one who stepped off is not; an acorn by its horn goes up as one big clod and
## lies down again); the ram (a 0.5 s step back with its strip, the player hurt and not
## shoved, a sidestep spares them, a trunk sticks its horn); the kick (behind 0.8 s: hurt,
## at its side: not); the tilt (one side push does not throw it, two do, the front adds
## none, side compression throws it, on its back the front takes ×1.5, steady after it
## stands up); the flight (the circle locks, the player inside is hurt, one who left is not,
## compression drops it); the dead end (it flies out); the reward (10 kills, a mutation
## ripe, none of it to the Rejection); the cap; touching it is safe.
## Run: godot --headless --path . --script tests/test_rhino_beetle.gd

const RHINO_SCENE := preload("res://enemies/rhino_beetle/rhino_beetle.tscn")
const State := NelvarRhinoBeetle.State
## Physics frames a second: timings are counted in frames.
var _ticks := float(Engine.physics_ticks_per_second)


## A map that holds the Rejection at 90 while its boss lives.
class CapMap extends Node2D:
	var player: NelvarPlayer
	var boss_alive := true

	func rejection_cap() -> float:
		return 90.0 if boss_alive else NelvarRejectionState.FULL


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	_check_health()
	await _check_armor()
	await _check_phase()
	await _check_toss(false)
	await _check_toss(true)
	await _check_acorn()
	await _check_ram(false)
	await _check_ram(true)
	await _check_stuck()
	await _check_kick(true)
	await _check_kick(false)
	await _check_tilt()
	await _check_steady()
	await _check_flight(false)
	await _check_flight(true)
	await _check_flight_hold()
	await _check_dead_end()
	await _check_reward()
	await _check_cap()
	await _check_touch()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d rhino beetle checks; art, health, armour, phase, toss, acorn, ram, kick, tilt, flight, dead end, reward, cap, touch." % _checks)


## A beetle at `at` looking along `angle`, in its fight with every attack waiting (the case
## readies the one it checks).
func _add_beetle(at: Vector2, angle: float) -> NelvarRhinoBeetle:
	var beetle := RHINO_SCENE.instantiate() as NelvarRhinoBeetle
	beetle.position = at
	beetle.location_number = 1
	_world.add_child(beetle)
	beetle._facing = angle
	beetle.begin_fight()
	beetle._toss_cooldown_left = 100.0
	beetle._ram_cooldown_left = 100.0
	beetle._kick_cooldown_left = 100.0
	beetle._flight_cooldown_left = 100.0
	beetle._gap_left = 0.0
	beetle._place_hurtbox()
	return beetle


## A world with the player at `player_at` and a beetle at the origin looking right.
func _scene(player_at: Vector2) -> Array:
	_fresh_world()
	var player := _add_player(player_at)
	var beetle := _add_beetle(Vector2.ZERO, 0.0)
	await _wait_frames(2)
	return [player, beetle]


## Waits until the beetle is in `state` (at most `frames`); false if it never is.
func _until(beetle: NelvarRhinoBeetle, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(beetle) or beetle.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(beetle) and beetle.state() == state


func _check_art() -> void:
	_fresh_world()
	var beetle := RHINO_SCENE.instantiate() as NelvarRhinoBeetle
	_world.add_child(beetle)
	NelvarRhinoBeetleArt.stop_warming()
	var look := NelvarRhinoBeetleArt.look_of(beetle)
	var started := Time.get_ticks_msec()
	var seen := {}
	var empty := 0
	for pose in NelvarRhinoBeetle.Pose.values():
		for painted in NelvarRhinoBeetleArt.PAINTED:
			var image := NelvarRhinoBeetleArt.paint(look, pose, painted)
			if image == null or image.is_invisible():
				empty += 1
			else:
				seen[image.get_data()] = true
	var count := NelvarRhinoBeetle.Pose.size() * NelvarRhinoBeetleArt.PAINTED
	print("Rhino art: %d images in %d ms" % [count, Time.get_ticks_msec() - started])
	_check(empty == 0 and seen.size() == count, "Art: %d empty, %d unique of %d" % [empty, seen.size(), count])


## 8000 on the first map, 35% more for each map before it.
func _check_health() -> void:
	_fresh_world()
	var beetle := RHINO_SCENE.instantiate() as NelvarRhinoBeetle
	beetle.location_number = 3
	_world.add_child(beetle)
	_check(is_equal_approx(beetle.max_health, 13600.0) and is_equal_approx(beetle.health, 13600.0),
		"Health on the third map: %.0f, not 13600" % beetle.max_health)


func _check_armor() -> void:
	var made: Array = await _scene(Vector2(600, 400))
	var beetle: NelvarRhinoBeetle = made[1]
	var before := beetle.health
	beetle.take_damage(100.0, Vector2(300, 0))
	_check(is_equal_approx(before - beetle.health, 20.0), "A shot into its front took %.0f of 100" % (before - beetle.health))
	before = beetle.health
	beetle.take_damage(100.0, Vector2(-300, 0))
	_check(is_equal_approx(before - beetle.health, 100.0), "A shot into its back took %.0f of 100" % (before - beetle.health))
	# Its rear, past the round body, is still hit: the capsule on the Enemies layer.
	var query := PhysicsPointQueryParameters2D.new()
	query.position = Vector2(-80.0, -NelvarRhinoBeetle.HURTBOX_LIFT)
	query.collision_mask = NelvarEnemyHurtbox.LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var hits := beetle.get_world_2d().direct_space_state.intersect_point(query, 4)
	var hurtbox := false
	for hit in hits:
		hurtbox = hurtbox or hit.collider is NelvarEnemyHurtbox
	_check(hurtbox, "Nothing of it on the Enemies layer at its rear (%d hits)" % hits.size())


func _check_phase() -> void:
	var made: Array = await _scene(Vector2(600, 400))
	var beetle: NelvarRhinoBeetle = made[1]
	var phases: Array[int] = []
	beetle.phase_changed.connect(func(phase: int) -> void: phases.append(phase))
	beetle.take_damage(beetle.max_health * 0.5 + 1.0, Vector2(-300, 0))
	_check(phases == [1] and beetle.state() == State.ROAR,
		"Half its health: phases %s, state %d (not the roar)" % [phases, beetle.state()])
	beetle._enter(State.FIGHT)
	beetle._start_dig()
	_check(beetle.clods().size() == beetle.pebbles_2, "In phase 2 it tossed %d pebbles" % beetle.clods().size())


## The player 400 ahead. `step_off`: they leave the marks once they lock.
func _check_toss(step_off: bool) -> void:
	var made: Array = await _scene(Vector2(400, 0))
	var player: NelvarPlayer = made[0]
	var beetle: NelvarRhinoBeetle = made[1]
	beetle._toss_cooldown_left = 0.0
	var context := "Toss (stepped off): " if step_off else "Toss: "
	if not await _until(beetle, State.DIG, 30):
		_check(false, context + "it never dug (state %d)" % beetle.state())
		return
	var health := player.health
	var clods := beetle.clods().duplicate()
	var moved := false
	var hurt_after := -1.0
	for i in 180:
		await _wait_frames(1)
		if step_off and not moved and not clods.is_empty() and is_instance_valid(clods[0]) and clods[0].is_locked():
			moved = true
			player.global_position = Vector2(400, 220)
		if hurt_after < 0.0 and player.health < health:
			hurt_after = (i + 1) / _ticks
		if clods.all(func(clod: Variant) -> bool: return not is_instance_valid(clod)):
			break
	if step_off:
		_check(moved and player.health == health, context + "moved %s, the player lost %.0f" % [moved, health - player.health])
	else:
		_check(clods.size() == beetle.pebbles and is_equal_approx(health - player.health, beetle.pebble_damage) and hurt_after >= 0.9,
			context + "%d pebbles, the player lost %.0f, %.2f s after the marks showed" % [
			clods.size(), health - player.health, hurt_after])


## An acorn by its horn: one big clod, the acorn taken up and laid down again where it falls.
func _check_acorn() -> void:
	var made: Array = await _scene(Vector2(400, 300))
	var beetle: NelvarRhinoBeetle = made[1]
	var falling := NelvarFalling.new()
	falling._actors = _world
	_world.add_child(falling)
	falling.lay_acorn(beetle.horn_point() + Vector2(10, 0))
	await _wait_frames(1)
	beetle.falling = falling
	beetle._start_dig()
	var clods := beetle.clods()
	_check(clods.size() == 1 and clods[0].acorn and clods[0].radius == beetle.acorn_radius and falling.lying.is_empty(),
		"Acorn: %d clods, the acorn left lying: %d" % [clods.size(), falling.lying.size()])
	beetle._toss()
	await _wait_frames(roundi(beetle.toss_flight * 60.0) + 6)
	_check(falling.lying.size() == 1, "The tossed acorn did not lie down again (%d lying)" % falling.lying.size())


## The player 150 ahead. `sidestep`: they step aside once the strip locks.
func _check_ram(sidestep: bool) -> void:
	var made: Array = await _scene(Vector2(150, 0))
	var player: NelvarPlayer = made[0]
	var beetle: NelvarRhinoBeetle = made[1]
	beetle._ram_cooldown_left = 0.0
	var context := "Ram (sidestep): " if sidestep else "Ram: "
	if not await _until(beetle, State.BACKSTEP, 30):
		_check(false, context + "it never stepped back (state %d)" % beetle.state())
		return
	var health := player.health
	var marked := beetle.ram_mark().is_shown()
	var stepped := false
	var frames := 0
	while beetle.state() == State.BACKSTEP and frames < 120:
		frames += 1
		if sidestep and not stepped and beetle.ram_mark().is_locked():
			stepped = true
			player.global_position = Vector2(150, 170)
		await _wait_frames(1)
	var backstep := frames / _ticks
	var at := player.global_position
	await _until(beetle, State.FIGHT, 120)
	if sidestep:
		_check(stepped and player.health == health, context + "stepped %s, the player lost %.0f" % [stepped, health - player.health])
		return
	_check(marked and backstep >= beetle.backstep_time - 0.05, context + "mark %s, the step back %.2f s" % [marked, backstep])
	_check(is_equal_approx(health - player.health, beetle.ram_damage) and player.global_position.distance_to(at) < 4.0,
		context + "the player lost %.0f, moved %.0f" % [health - player.health, player.global_position.distance_to(at)])


## A trunk ahead and nobody on the strip: its horn sticks.
func _check_stuck() -> void:
	var made: Array = await _scene(Vector2(-700, 0))
	var beetle: NelvarRhinoBeetle = made[1]
	var trunk := StaticBody2D.new()
	trunk.collision_layer = NelvarObstacle.WORLD_LAYER
	trunk.collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 40.0
	shape.shape = circle
	trunk.add_child(shape)
	trunk.position = Vector2(250, 0)
	_world.add_child(trunk)
	await _wait_frames(2)
	beetle._facing = 0.0
	beetle._ram()
	_check(await _until(beetle, State.STUCK, 40), "Rammed into a trunk: state %d, not stuck" % beetle.state())


## `behind`: the player at its back, else at its side; 2.5 s.
func _check_kick(behind: bool) -> void:
	var made: Array = await _scene(Vector2(-120, 0) if behind else Vector2(0, 120))
	var player: NelvarPlayer = made[0]
	var beetle: NelvarRhinoBeetle = made[1]
	beetle._kick_cooldown_left = 0.0
	var health := player.health
	var winding := -1.0
	for i in 150:
		await _wait_frames(1)
		if winding < 0.0 and beetle.state() == State.KICK_WINDUP:
			winding = (i + 1) / _ticks
		if player.health < health:
			break
	if behind:
		_check(is_equal_approx(health - player.health, beetle.kick_damage) and winding >= beetle.kick_delay - 0.05,
			"Kick: the player behind lost %.0f, the windup %.2f s in" % [health - player.health, winding])
	else:
		_check(winding < 0.0 and player.health == health,
			"Kick: the player at its side lost %.0f (windup %.2f s in)" % [health - player.health, winding])


func _check_tilt() -> void:
	var made: Array = await _scene(Vector2(0, -130))
	var beetle: NelvarRhinoBeetle = made[1]
	var push := Vector2(0, beetle.wave_force)
	beetle.apply_knockback(push)
	_check(not beetle.is_flipped() and beetle.tilt > 0.0, "One side push: flipped %s, tilt %.0f" % [beetle.is_flipped(), beetle.tilt])
	beetle.apply_knockback(push)
	_check(beetle.is_flipped(), "Two side pushes did not throw it on its back (tilt %.0f)" % beetle.tilt)
	var before := beetle.health
	beetle.take_damage(100.0, Vector2(300, 0))
	_check(is_equal_approx(before - beetle.health, 150.0), "On its back a shot into its front took %.0f of 100" % (before - beetle.health))
	# The front: no tilt.
	made = await _scene(Vector2(0, -130))
	beetle = made[1]
	beetle.apply_knockback(Vector2(-beetle.wave_force, 0))
	_check(beetle.tilt == 0.0 and not beetle.is_flipped(), "A push into its front tilted it %.0f" % beetle.tilt)
	# Compression with the player at its side.
	beetle.apply_hold(1.0)
	_check(beetle.is_flipped(), "Compression from its side did not throw it (state %d)" % beetle.state())


## Back on its feet it is steady: two side pushes do not throw it.
func _check_steady() -> void:
	var made: Array = await _scene(Vector2(0, -130))
	var beetle: NelvarRhinoBeetle = made[1]
	beetle._flip()
	beetle._state_time = 0.0
	if not await _until(beetle, State.FIGHT, 90):
		_check(false, "Never stood up (state %d)" % beetle.state())
		return
	var side := beetle.facing().orthogonal()
	for i in 2:
		beetle.apply_knockback(-side * beetle.wave_force)
	_check(not beetle.is_flipped(), "Two side pushes threw it right after it stood up")


## In phase 2 it flies onto the player 400 away. `leave`: they walk out of the circle once
## it locks.
func _check_flight(leave: bool) -> void:
	var made: Array = await _scene(Vector2(400, 0))
	var player: NelvarPlayer = made[0]
	var beetle: NelvarRhinoBeetle = made[1]
	beetle.phase = 1
	beetle._start_takeoff(true)
	var health := player.health
	var locked := false
	var left := false
	for i in 150:
		await _wait_frames(1)
		locked = locked or beetle.landing_mark().is_locked()
		if leave and locked and not left:
			left = true
			player.global_position = Vector2(400, 260)
		if beetle.state() == State.LANDED:
			break
	var context := "Flight (left): " if leave else "Flight: "
	if leave:
		_check(left and player.health == health, context + "left %s, the player lost %.0f" % [left, health - player.health])
	else:
		_check(locked and beetle.state() == State.LANDED and is_equal_approx(health - player.health, beetle.landing_damage),
			context + "locked %s, state %d, the player lost %.0f" % [locked, beetle.state(), health - player.health])


func _check_flight_hold() -> void:
	var made: Array = await _scene(Vector2(400, 0))
	var beetle: NelvarRhinoBeetle = made[1]
	beetle.phase = 1
	beetle._start_takeoff(true)
	await _until(beetle, State.FLIGHT, 60)
	var before := beetle.health
	beetle.apply_hold(1.0)
	_check(beetle.is_flipped() and is_equal_approx(before - beetle.health, beetle.drop_damage),
		"Compression in flight: state %d, it lost %.0f" % [beetle.state(), before - beetle.health])


## A wall between it and the player: it cannot get to them, and flies.
func _check_dead_end() -> void:
	_fresh_world()
	var player := _add_player(Vector2(800, 0))
	var wall := StaticBody2D.new()
	wall.collision_layer = NelvarObstacle.WORLD_LAYER
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(40, 3000)
	shape.shape = rect
	wall.add_child(shape)
	wall.position = Vector2(200, 0)
	_world.add_child(wall)
	var beetle := _add_beetle(Vector2.ZERO, 0.0)
	beetle.unreachable_time = 1.0
	var flew := false
	for i in 240:
		await _wait_frames(1)
		if beetle.state() == State.TAKEOFF or beetle.state() == State.FLIGHT:
			flew = true
			break
	_check(flew and player.global_position.x > 700.0, "Walled off from the player it never flew (state %d)" % beetle.state())


## Its death: 10 kills, a mutation ripe, the bar's signals.
func _check_reward() -> void:
	var made: Array = await _scene(Vector2(600, 400))
	var player: NelvarPlayer = made[0]
	var beetle: NelvarRhinoBeetle = made[1]
	var director := player.get_node(^"Mutations") as NelvarMutationDirector
	var threshold := director.threshold
	var kills := player.level_kills
	var shown := []
	var defeated := [false]
	beetle.health_changed.connect(func(current: float, _maximum: float) -> void: shown.append(current))
	beetle.defeated.connect(func() -> void: defeated[0] = true)
	beetle.take_damage(100.0, Vector2(-300, 0))
	_check(not shown.is_empty() and is_equal_approx(shown.back(), beetle.max_health - 100.0),
		"The bar was told %s after a hit of 100" % [shown])
	beetle.take_damage(beetle.max_health, Vector2(-300, 0))
	_check(player.level_kills == kills + 10 and director.threshold > threshold and defeated[0],
		"Its death: kills %d -> %d, a mutation ripe %s, defeated %s" % [kills, player.level_kills,
		director.threshold > threshold, defeated[0]])


## The Rejection stops at the cap while the boss lives; its kills do not move it; its
## death gives the last 10 at once.
func _check_cap() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var map := CapMap.new()
	map.player = player
	_world.add_child(map)
	var state := NelvarRejectionState.new()
	state.level = 85.0
	var rejection := NelvarRejection.new()
	rejection.setup(map, state)
	map.add_child(rejection)
	rejection.set_process(false)
	var capped := [false]
	rejection.capped.connect(func() -> void: capped[0] = true)
	rejection.add(10.0)
	_check(is_equal_approx(state.level, 90.0) and capped[0] and rejection.is_capped(),
		"With the boss alive the level went to %.1f (capped %s)" % [state.level, capped[0]])
	rejection.force_level(80.0)
	player.register_kill(10.0, false)
	_check(is_equal_approx(state.level, 80.0), "The boss's kills moved the Rejection to %.1f" % state.level)
	rejection.force_level(90.0)
	map.boss_alive = false
	rejection.boss_defeated()
	_check(state.level >= NelvarRejectionState.FULL and rejection.is_full()
		and rejection.phase == NelvarRejection.Phase.GROWING,
		"Its death: level %.1f, full %s, phase %d (the rupture waits)" % [state.level, rejection.is_full(), rejection.phase])


## Standing against it does nothing.
func _check_touch() -> void:
	var made: Array = await _scene(Vector2(-90, 0))
	var player: NelvarPlayer = made[0]
	var health := player.health
	await _wait_frames(60)
	_check(player.health == health, "Touching it the player lost %.0f" % (health - player.health))
