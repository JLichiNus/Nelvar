extends "res://tests/support/enemy_test.gd"
## The Mushroom in a bare world (no map: its clouds are its own, NelvarSporeClouds.find_or_make):
## asleep it is a puffball (compression does not pick it, the same look); the player near
## wakes it with a shudder before anything else; a volley lays three sprouts by the player
## that pop 2–3 s after they fall into clouds that hurt, and walking off as the ring goes
## solid is safe; a hit pops a sprout at once; up close it lets out a cloud after its hiss
## (walking off at once is safe) and lies let out with no attacks; the first hit asleep is
## doubled and stuns it; compression breaks off a volley; the wave drives a sprout's cloud,
## which hurts an enemy but not the Mushroom; it is not the spawner's, counts as one kill and
## its sprouts pop after its death.
## Run: godot --headless --path . --script tests/test_mushroom.gd

const MUSHROOM_SCENE := preload("res://enemies/mushroom/mushroom.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const WAVE_SCENE := preload("res://attacks/wind_wave/wind_wave.tscn")
const State = NelvarMushroom.State
const SEED := 4242


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_disguise()
	await _check_wake()
	await _check_volley()
	await _check_walk_off()
	await _check_shot_pops()
	await _check_puff()
	await _check_puff_walk_off()
	await _check_sleeper()
	await _check_hold()
	await _check_clouds()
	await _check_count()
	await _check_path()
	_release()
	_world.free()
	_finish("%d mushroom checks; disguise, wake, volley, walk-off, shot, cloud up close, sleeper, hold, clouds, count, path." % _checks)


func _add_mushroom(at: Vector2) -> NelvarMushroom:
	var mushroom := MUSHROOM_SCENE.instantiate() as NelvarMushroom
	mushroom.appearance_seed = SEED
	mushroom.position = at
	_world.add_child(mushroom)
	return mushroom


## Awake at once (as if it had shuddered), its next volley in `volley_in`.
func _wake_now(mushroom: NelvarMushroom, volley_in: float) -> void:
	mushroom._reveal()
	mushroom._awake(volley_in)


func _clouds() -> NelvarSporeClouds:
	for child in _world.get_children():
		if child is NelvarSporeClouds:
			return child
	return null


func _cloud_count() -> int:
	var clouds := _clouds()
	return 0 if clouds == null else clouds.clouds.size()


func _check_disguise() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2(401, 199))
	await _wait_frames(3)
	var look := NelvarPuffballLook.paint(mushroom.global_position, mushroom.look_radius, SEED, NelvarPuffballLook.State.WHOLE)
	var texture := mushroom.body.texture
	_check(not mushroom.can_be_held() and mushroom.state() == State.DORMANT and texture != null
		and texture.get_image().get_data() == look.image.get_data()
		and mushroom.body.offset * NelvarMushroom.STEP == look.local_rect.position
		and mushroom.global_position == Vector2(400, 200) and mushroom.visual.scale == Vector2.ONE
		and mushroom.outline.process_mode == Node.PROCESS_MODE_DISABLED,
		"Asleep, the Mushroom is not a puffball (look, place, outline or compression)")


func _check_wake() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	_add_player(Vector2(200, 0))
	var woke := -1
	var awake := -1
	var early := false
	for frame in 150:
		await physics_frame
		if woke < 0 and mushroom.state() == State.WAKE:
			woke = frame
		if woke >= 0 and awake < 0 and mushroom.state() != State.WAKE:
			awake = frame
		if awake < 0 and (not mushroom.sprouts().is_empty() or _cloud_count() > 0):
			early = true
	_check(woke >= 0 and awake > woke and (awake - woke) / 60.0 >= mushroom.wake_time - 0.02 and not early,
		"The wake: started %d, ended %d, attacked before its end %s" % [woke, awake, early])


func _check_volley() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	mushroom.volley_gap = Vector2(30, 30)
	var player := _add_player(Vector2(260, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 0.0)
	var frames := 0
	while mushroom.sprouts().is_empty() and frames < 120:
		await physics_frame
		frames += 1
	var sprouts := mushroom.sprouts().duplicate()
	var spots: Array[Vector2] = []
	for sprout in sprouts:
		spots.append(sprout.global_position)
	var side := (Vector2(0, 70) / NelvarMushroom.STEP).round() * NelvarMushroom.STEP
	var placed := sprouts.size() == 3 and spots.has(Vector2(260, 0)) and spots.has(Vector2(260, 0) + side) \
		and spots.has(Vector2(260, 0) - side)
	_check(placed and sprouts.all(func(s: NelvarMushroomSprout) -> bool: return s.phase == NelvarMushroomSprout.Phase.FLYING),
		"The volley: %d sprouts at %s after %d frames" % [sprouts.size(), spots, frames])
	if sprouts.is_empty():
		return
	var middle: NelvarMushroomSprout = sprouts[0]
	for sprout in sprouts:
		if sprout.global_position == Vector2(260, 0):
			middle = sprout
	while not middle.is_planted():
		await physics_frame
	var health := player.health
	var down := 0
	while middle.is_planted() and down < 400:
		await physics_frame
		down += 1
	await _wait_frames(1)
	_check(down / 60.0 >= mushroom.sprout_fuse.x - 0.02 and down / 60.0 <= mushroom.sprout_fuse.y + 0.02
		and player.health == health - mushroom.sprout_player_damage,
		"A sprout popped %.2f s after its fall, the player lost %s" % [down / 60.0, health - player.health])


func _check_walk_off() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	mushroom.volley_gap = Vector2(30, 30)
	var player := _add_player(Vector2(260, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 0.0)
	while mushroom.sprouts().size() < 3:
		await physics_frame
	var middle: NelvarMushroomSprout = null
	for sprout in mushroom.sprouts():
		if sprout.global_position == Vector2(260, 0):
			middle = sprout
	while is_instance_valid(middle) and middle.time_left() > middle.warn:
		await physics_frame
	var health := player.health
	_press(Vector2.RIGHT)
	await create_timer(middle.warn + 1.2).timeout
	_release()
	_check(player.health == health and _cloud_count() > 0, "Walking off a sprout as its ring went solid: hurt %s" % (health - player.health))


func _check_shot_pops() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	mushroom.volley_gap = Vector2(30, 30)
	_add_player(Vector2(260, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 0.0)
	while mushroom.sprouts().is_empty() or not mushroom.sprouts()[0].is_planted():
		await physics_frame
	var sprout := mushroom.sprouts()[0]
	var before := _cloud_count()
	await _wait_frames(2)
	sprout.get_node("Hit").call("take_damage", 10.0)
	_check(_cloud_count() == before + 1 and not sprout.is_live() and sprout.time_left() == 0.0,
		"A hit did not pop a sprout at once")


func _check_puff() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	var player := _add_player(Vector2(300, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 30.0)
	player.global_position = Vector2(80, 0)
	var puffed := -1
	var cloud := -1
	for frame in 60:
		await physics_frame
		if puffed < 0 and mushroom.state() == State.PUFF:
			puffed = frame
		if cloud < 0 and _cloud_count() > 0:
			cloud = frame
			break
	_check(puffed >= 0 and cloud > puffed and absf((cloud - puffed) / 60.0 - mushroom.puff_time) < 0.04,
		"The cloud up close: the hiss at %d, the cloud at %d" % [puffed, cloud])
	var deflated := 0
	var attacked := false
	var clouds := _cloud_count()
	while mushroom.state() == State.DEFLATED and deflated < 400:
		await physics_frame
		deflated += 1
		attacked = attacked or not mushroom.sprouts().is_empty() or _cloud_count() > clouds
	_check(deflated / 60.0 >= mushroom.deflated_time - 0.02 and not attacked,
		"Let out for %.2f s, attacked %s" % [deflated / 60.0, attacked])


func _check_puff_walk_off() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	var player := _add_player(Vector2(80, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 30.0)
	while mushroom.state() != State.PUFF:
		await physics_frame
	var health := player.health
	_press(Vector2.RIGHT)
	await create_timer(mushroom.puff_time + 2.0).timeout
	_release()
	_check(player.health == health and _cloud_count() > 0, "Walking off at the hiss: hurt %s" % (health - player.health))


func _check_sleeper() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	await _wait_frames(2)
	var full := mushroom.health
	mushroom.take_damage(10.0)
	var stunned := mushroom.state() == State.STUNNED
	await _wait_frames(2)
	mushroom.take_damage(10.0)
	_check(stunned and is_equal_approx(mushroom.health, full - 30.0) and _cloud_count() == 0,
		"The first hit asleep: stunned %s, health %s of %s, clouds %d" % [stunned, mushroom.health, full, _cloud_count()])


func _check_hold() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	mushroom.volley_gap = Vector2(30, 30)
	_add_player(Vector2(260, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 0.0)
	while mushroom.state() != State.AIM:
		await physics_frame
	mushroom.apply_hold(0.5)
	await create_timer(mushroom.aim_time + 0.6).timeout
	_check(mushroom.sprouts().is_empty() and mushroom.state() == State.AWAKE, "Compression did not break off the volley")


func _check_clouds() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	var hopper := HOPPER_SCENE.instantiate() as NelvarEnemy
	hopper.position = Vector2(40, 0)
	_world.add_child(hopper)
	var player := _add_player(Vector2(-600, 0))
	await _wait_frames(2)
	_wake_now(mushroom, 30.0)
	var clouds := mushroom._clouds()
	var health := mushroom.health
	var hopper_health := hopper.health
	# The hopper stands off the Mushroom's foot (it blocks the way as a puffball's does).
	clouds.add((hopper.global_position + mushroom.global_position) * 0.5, 120.0, 1.0, 3.0, 8.0, 0.01)
	await _wait_frames(3)
	_check(hopper.health < hopper_health and mushroom.health == health, "A cloud: the hopper %s → %s, the Mushroom %s → %s"
		% [hopper_health, hopper.health, health, mushroom.health])
	var cloud := clouds.add(Vector2(-300, 300), 56.0, 1.5, 4.0, 8.0, 0.3)
	await _wait_frames(2)
	var start := cloud.center
	var wave := WAVE_SCENE.instantiate() as Node2D
	_world.add_child(wave)
	wave.call("launch", start + Vector2(-80, 0), Vector2.RIGHT)
	await create_timer(0.6).timeout
	_check(cloud.center.x > start.x + 40.0, "The wave did not drive a sprout's cloud")
	player.queue_free()


func _check_count() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	mushroom.volley_gap = Vector2(30, 30)
	var player := _add_player(Vector2(260, 0))
	player.god_mode = true
	var kills := [0]
	player.enemy_killed.connect(func() -> void: kills[0] += 1)
	await _wait_frames(2)
	_wake_now(mushroom, 0.0)
	while mushroom.sprouts().size() < 3:
		await physics_frame
	var sprouts := mushroom.sprouts().duplicate()
	var before := _cloud_count()
	var head := mushroom.head_count()
	mushroom.take_damage(1.0e6)
	await create_timer(mushroom.flight_time + mushroom.sprout_fuse.y + 0.3).timeout
	var popped := 0
	for sprout: NelvarMushroomSprout in sprouts:
		if not is_instance_valid(sprout) or not sprout.is_live():
			popped += 1
	_check(head == 0 and kills[0] == 1 and popped == 3 and _cloud_count() >= before + 3,
		"Count: head %d, kills %d, sprouts popped after its death %d" % [head, kills[0], popped])


## On a late map a path volley lays 3–4 sprouts on the line from it through the player,
## popping one after another outward.
func _check_path() -> void:
	_fresh_world()
	var mushroom := _add_mushroom(Vector2.ZERO)
	mushroom.volley_gap = Vector2(30, 30)
	mushroom.location_number = 3
	mushroom.path_chance = 1.0
	_add_player(Vector2(260, 130))
	await _wait_frames(2)
	_wake_now(mushroom, 0.0)
	var frames := 0
	while mushroom.sprouts().is_empty() and frames < 120:
		await physics_frame
		frames += 1
	var sprouts := mushroom.sprouts().duplicate()
	var way := Vector2(260, 130).normalized()
	var off_line := 0
	var out_of_order := 0
	for i in sprouts.size():
		var at: Vector2 = sprouts[i].global_position
		if absf(way.orthogonal().dot(at)) > NelvarMushroom.STEP:
			off_line += 1
		if i > 0 and (way.dot(at) <= way.dot(sprouts[i - 1].global_position)
				or not is_equal_approx(sprouts[i].fuse - sprouts[i - 1].fuse, mushroom.path_step)):
			out_of_order += 1
	_check(sprouts.size() >= 3 and sprouts.size() <= 4 and off_line == 0 and out_of_order == 0,
		"The path: %d sprouts, %d off the line, %d not popping in turn outward" % [sprouts.size(), off_line, out_of_order])
