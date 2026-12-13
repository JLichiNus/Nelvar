extends "res://tests/support/enemy_test.gd"
## The Snowballs: a shot at a Snowball's face is dodged, one at its back hurts, and so does
## one at its face while it aims; the throw flies 0.5 s after the windup starts and hurts
## the player on its line, not one who stepped aside after the lock; an LMB shot breaks
## an icicle and a wave sends it into another Snowball; the stab hurts in front, not a
## player who got behind; three near a noticed player huddle for 1 s into one clump of
## three (health and share added); a wave breaks a huddle up and breaks a clump into three
## with the health split, which the same wave does not hit again; a charge into a wall
## breaks the clump into three tumbling; a Snowball is a third of a kill, a clump a whole
## one; the spawner counts a clump as three.
## Run: godot --headless --path . --script tests/test_snowballs.gd

const SNOWBALL_SCENE := preload("res://enemies/snowball/snowball.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const WAVE_SCENE := preload("res://attacks/wind_wave/wind_wave.tscn")
const State := NelvarSnowball.State


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_dodge()
	await _check_aim_open()
	await _check_throw()
	await _check_step_aside()
	await _check_icicle_shot()
	await _check_icicle_wave()
	await _check_stab()
	await _check_clump()
	await _check_wave_huddle()
	await _check_wave_clump()
	await _check_wall()
	await _check_kills()
	await _check_spawner()
	await _check_volley()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d snowball checks; art, dodge, aim, throw, step, icicle, stab, clump, wave, wall, kills, spawner, volley."
		% _checks)


## A Snowball at `at` looking right that neither rolls nor starts anything by itself.
func _add_snowball(at: Vector2) -> NelvarSnowball:
	var snowball := SNOWBALL_SCENE.instantiate() as NelvarSnowball
	snowball.position = at
	snowball.roll_speed = 0.0
	snowball.patrol_speed = 0.0
	snowball.clump_speed = 0.0
	_world.add_child(snowball)
	snowball._facing = 0.0
	snowball.roll_turn = 0.0
	snowball.stand_turn = 0.0
	snowball._throw_left = 100.0
	snowball._stab_wish_left = 100.0
	snowball._charge_left = 100.0
	return snowball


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


func _wave(at: Vector2, way: Vector2, damage: float, push := 550.0) -> NelvarWindWave:
	var wave := WAVE_SCENE.instantiate() as NelvarWindWave
	_world.add_child(wave)
	wave.damage = damage
	wave.knockback_force = push
	wave.cast_from = at - way * 40.0
	wave.launch(at, way)
	return wave


func _snowballs() -> Array[NelvarSnowball]:
	var found: Array[NelvarSnowball] = []
	for node in root.get_tree().get_nodes_in_group(&"enemies"):
		if node is NelvarSnowball:
			found.append(node)
	return found


func _icicle() -> NelvarIcicle:
	for node in _world.get_children():
		if node is NelvarIcicle:
			return node
	return null


func _check_art() -> void:
	_fresh_world()
	var snowball := _add_snowball(Vector2.ZERO)
	var seen := {}
	var empty := 0
	var count := 0
	for pose in NelvarSnowball.Pose.values():
		var views: Array = [NelvarSnowball.View.FRONT] if pose >= NelvarSnowball.Pose.CLUMP_0 \
			else NelvarSnowball.View.values()
		for view: int in views:
			var image := NelvarSnowballArt.paint(snowball, view, pose)
			empty += 1 if image.is_invisible() else 0
			seen[image.get_data()] = true
			count += 1
	var icicle := NelvarIcicle.new()
	icicle.setup(snowball)
	for index in NelvarSnowballArt.ICICLE_DIRECTIONS:
		for colors in [icicle.palette(false), icicle.palette(true)]:
			var image := NelvarSnowballArt.paint_icicle(colors, index)
			empty += 1 if image.is_invisible() else 0
			seen[image.get_data()] = true
			count += 1
	icicle.free()
	_check(empty == 0 and seen.size() >= count - 2, "Art: %d empty, %d unique of %d" % [empty, seen.size(), count])


func _check_dodge() -> void:
	_fresh_world()
	var snowball := _add_snowball(Vector2.ZERO)
	await _wait_frames(2)
	_shoot(Vector2(220, -4), Vector2(0, -4))
	await _wait_frames(30)
	var moved := snowball.global_position.length()
	_check(snowball.health == snowball.max_health and moved > 30.0,
		"A shot at the face: health %.0f, moved %.0f" % [snowball.health, moved])
	_fresh_world()
	snowball = _add_snowball(Vector2.ZERO)
	await _wait_frames(2)
	_shoot(Vector2(-220, -4), Vector2(0, -4))
	await _wait_frames(30)
	_check(snowball.health < snowball.max_health, "A shot at the back did not hurt")


func _check_aim_open() -> void:
	_fresh_world()
	_add_player(Vector2(300, 0))
	var snowball := _add_snowball(Vector2.ZERO)
	await _wait_frames(2)
	snowball._start_aim()
	await _wait_frames(3)
	_shoot(Vector2(200, -4), Vector2(0, -4))
	await _wait_frames(15)
	_check(snowball.health < snowball.max_health, "Aiming, a shot at the face was dodged")


## A Snowball at the origin starting to aim at a player at (200, 0).
func _aiming() -> Array:
	_fresh_world()
	var player := _add_player(Vector2(200, 0))
	var snowball := _add_snowball(Vector2.ZERO)
	await _wait_frames(2)
	snowball._start_aim()
	return [player, snowball]


func _check_throw() -> void:
	var made: Array = await _aiming()
	var player: NelvarPlayer = made[0]
	var snowball: NelvarSnowball = made[1]
	var health := player.health
	await _wait_frames(int(snowball.aim_time * 60.0) - 3)
	_check(_icicle() == null and snowball.state() == State.AIM, "The icicle flew before %.1f s" % snowball.aim_time)
	await _wait_frames(50)
	_check(is_equal_approx(player.health, health - snowball.icicle_damage),
		"The icicle took %.0f health from the player on its line" % (health - player.health))


func _check_step_aside() -> void:
	var made: Array = await _aiming()
	var player: NelvarPlayer = made[0]
	var snowball: NelvarSnowball = made[1]
	await _wait_frames(int((snowball.aim_time - snowball.aim_lock_time) * 60.0) + 2)
	await _place(player, Vector2(200, 60))
	var health := player.health
	await _wait_frames(60)
	_check(player.health == health, "A player who stepped aside after the lock was hit")


func _check_icicle_shot() -> void:
	var made: Array = await _aiming()
	var snowball: NelvarSnowball = made[1]
	await _wait_frames(int(snowball.aim_time * 60.0) + 4)
	var icicle := _icicle()
	if icicle == null:
		_check(false, "No icicle to shoot")
		return
	_shoot(Vector2(170, 0), icicle.global_position)
	await _wait_frames(6)
	_check(not is_instance_valid(icicle) or icicle.is_broken(), "An LMB shot did not break the icicle")


func _check_icicle_wave() -> void:
	_fresh_world()
	var thrower := _add_snowball(Vector2(-400, 300))
	var target := _add_snowball(Vector2(-120, 0))
	await _wait_frames(2)
	var icicle := NelvarIcicle.new()
	icicle.setup(thrower)
	_world.add_child(icicle)
	icicle.launch(Vector2(40, 0), Vector2.RIGHT)
	_wave(Vector2(110, 0), Vector2.LEFT, 0.0, 0.0)
	await _wait_frames(40)
	_check(is_equal_approx(target.health, target.max_health - thrower.deflected_damage),
		"A turned icicle took %.0f from another Snowball" % (target.max_health - target.health))


func _stab_case(behind: bool) -> float:
	_fresh_world()
	var player := _add_player(Vector2(40, 0))
	var snowball := _add_snowball(Vector2.ZERO)
	await _wait_frames(2)
	snowball._stabbing = true
	snowball._start_stab()
	var health := player.health
	await _wait_frames(int((snowball.stab_windup - snowball.stab_lock_time) * 60.0) + 2)
	if behind:
		await _place(player, Vector2(-40, 0))
	await _wait_frames(30)
	return health - player.health


func _check_stab() -> void:
	var front := await _stab_case(false)
	var back := await _stab_case(true)
	_check(is_equal_approx(front, 4.0) and back == 0.0, "Stab: %.0f in front, %.0f behind" % [front, back])


## Three Snowballs of one band near the origin, the player at (400, 0) noticed.
func _three() -> Array[NelvarSnowball]:
	_fresh_world()
	_add_player(Vector2(400, 0))
	var three: Array[NelvarSnowball] = []
	for at in [Vector2(0, 0), Vector2(30, 0), Vector2(15, 25)]:
		three.append(_add_snowball(at))
	var group: Array[NelvarEnemy] = []
	group.assign(three)
	three[0].gather(group)
	await _wait_frames(3)
	return three


func _check_clump() -> void:
	var three := await _three()
	var band := three[0].band
	three[1].health = 50.0
	band.huddle_cooldown = 0.0
	var started := band.try_huddle(0.0)
	await _wait_frames(int(three[0].huddle_time * 60.0) + 4)
	var left := _snowballs()
	var clump := left[0] if left.size() == 1 else null
	_check(started and clump != null and clump.is_clump() and clump.head_count() == 3
		and is_equal_approx(clump.health, 170.0) and is_equal_approx(clump.kill_share, 1.0),
		"Huddle: started %s, %d left, health %.0f" % [started, left.size(), clump.health if clump else 0.0])


## A clump of three at the origin (the player at (400, 0)).
func _clump() -> NelvarSnowball:
	var three := await _three()
	var band := three[0].band
	band.start_huddle(three, Vector2(15, 8))
	band.huddle_left = 0.0
	await _wait_frames(3)
	return band.clump


func _check_wave_huddle() -> void:
	var three := await _three()
	var band := three[0].band
	band.start_huddle(three, Vector2(15, 8))
	await _wait_frames(10)
	_wave(Vector2(-60, 8), Vector2.RIGHT, 8.0)
	await _wait_frames(int(three[0].huddle_time * 60.0))
	_check(not band.is_huddling() and band.clump == null and _snowballs().size() == 3, "A wave did not break the huddle up")


func _check_wave_clump() -> void:
	var clump := await _clump()
	if clump == null:
		_check(false, "No clump to break")
		return
	_wave(clump.global_position + Vector2(-60, 0), Vector2.RIGHT, 50.0)
	await _wait_frames(4)
	var pieces := _snowballs()
	var healths: Array[float] = []
	for piece in pieces:
		healths.append(piece.health)
	await _wait_frames(15)
	var hit_again := false
	for i in pieces.size():
		hit_again = hit_again or pieces[i].health != healths[i]
	var even := pieces.size() == 3
	for health in healths:
		even = even and is_equal_approx(health, 130.0 / 3.0)
	_check(even and not hit_again and not pieces[0].is_clump(),
		"A wave into the clump: %d pieces, health %s, hit again %s" % [pieces.size(), healths, hit_again])


func _check_wall() -> void:
	var clump := await _clump()
	if clump == null:
		_check(false, "No clump to charge")
		return
	_rock(Rect2(150, -150, 40, 300))
	clump._start_charge()
	await _wait_frames(int(clump.charge_windup * 60.0) + 40)
	var pieces := _snowballs()
	var tumbling := 0
	for piece in pieces:
		tumbling += 1 if piece.state() == State.TUMBLE else 0
	_check(pieces.size() == 3 and tumbling == 3, "A charge into a wall: %d pieces, %d tumbling" % [pieces.size(), tumbling])


func _check_kills() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var snowball := _add_snowball(Vector2.ZERO)
	await _wait_frames(2)
	var kills := player.level_kills
	snowball.take_damage(snowball.max_health)
	var after_one := player.level_kills
	var clump := await _clump()
	player = root.get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	var before := player.level_kills
	if clump != null:
		clump.take_damage(clump.health)
	_check(after_one == kills and clump != null and player.level_kills == before + 1,
		"Kills: a Snowball gave %d, a clump %d" % [after_one - kills, player.level_kills - before])


func _check_spawner() -> void:
	var clump := await _clump()
	var spawner := NelvarEnemySpawner.new()
	spawner.auto_start = false
	_world.add_child(spawner)
	_add_snowball(Vector2(-300, 0))
	await _wait_frames(1)
	_check(clump != null and spawner._alive_count() == 4, "The spawner counted %d, not 4" % spawner._alive_count())


## On a late map a band on its ring throws a volley: every one of it aims at once and they
## all throw together.
func _check_volley() -> void:
	_fresh_world()
	_add_player(Vector2.ZERO)
	var band: Array[NelvarEnemy] = []
	for i in 4:
		var snowball := _add_snowball(Vector2.from_angle(TAU * i / 4.0 + 0.3) * 200.0)
		snowball.location_number = 3
		band.append(snowball)
	band[0].gather(band)
	await _wait_frames(2)
	var first := band[0] as NelvarSnowball
	first.band.alert()
	await _wait_frames(2)
	first.band._volley_left = 0.0
	await _wait_frames(2)
	var aiming := 0
	for snowball: NelvarSnowball in band:
		aiming += 1 if snowball.is_in_volley() else 0
	await _wait_frames(int(first.volley_time * 60.0) + 2)
	var icicles := 0
	for node in _world.get_children():
		icicles += 1 if node is NelvarIcicle else 0
	_check(aiming == 4 and icicles == 4, "Volley: %d of 4 aimed at once, %d icicles flew" % [aiming, icicles])
