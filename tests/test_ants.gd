extends "res://tests/support/enemy_test.gd"
## Ants: the art and its rearing silhouette, a column that walks its leader's trail round a
## wall in a line, the rear before a bite and the bite, a step away and compression that
## spare the player, a push that scatters the column and smudges the trail till the ants
## find a trail again, a third of a kill each, the spawner bringing a column at one spot,
## and rage: an enraged ant bites sooner and harder.
## Run: godot --headless --path . --script tests/test_ants.gd

const ANT_SCENE := preload("res://enemies/ants/ant.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	await _check_column()
	await _check_bite()
	await _check_dodge_and_hold()
	await _check_rage()
	await _check_push()
	await _check_kill_share()
	await _check_spawner()
	await _check_soldier()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d ant checks; art, column round a wall, bite, dodge, hold, rage, push, kill share, spawner, soldier." % _checks)


func _add_ant(at: Vector2) -> NelvarAnt:
	var ant := ANT_SCENE.instantiate() as NelvarAnt
	ant.position = at
	_world.add_child(ant)
	return ant


## A column of `count` ants in a line from `head` going `back`, gathered as the spawner does.
func _add_column(head: Vector2, back: Vector2, count: int) -> Array[NelvarAnt]:
	var ants: Array[NelvarAnt] = []
	var group: Array[NelvarEnemy] = []
	for i in count:
		var ant := _add_ant(head + back * 58.0 * i)
		ants.append(ant)
		group.append(ant)
	ants[0].gather(group)
	return ants


func _add_wall(at: Vector2, size: Vector2) -> void:
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	wall.add_child(shape)
	wall.position = at
	_world.add_child(wall)


## The topmost row with paint.
func _top(image: Image) -> int:
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.0:
				return y
	return image.get_height()


func _check_art() -> void:
	_fresh_world()
	var ant := _add_ant(Vector2.ZERO)
	var seen := {}
	var empty := 0
	for pose in NelvarAnt.Pose.values():
		var image := NelvarAntArt.paint(ant, pose)
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	_check(empty == 0, "%d ant poses are empty" % empty)
	_check(seen.size() == NelvarAnt.Pose.size(), "Ant poses repeat: %d unique" % seen.size())
	# The rear reads by the silhouette: the body stands much higher than walking.
	var walk := _top(NelvarAntArt.paint(ant, NelvarAnt.Pose.WALK_0))
	var rear := _top(NelvarAntArt.paint(ant, NelvarAnt.Pose.REAR))
	_check(walk - rear >= 4, "Rearing is only %d texels taller" % (walk - rear))


# A wall between the column and the player: the leader goes round it, the rest come round
# after it along the trail, in a line, not cutting through.
func _check_column() -> void:
	_fresh_world()
	_add_player(Vector2(1100, 0))
	_add_wall(Vector2(300, 0), Vector2(30, 300))
	var ants := _add_column(Vector2(100, 0), Vector2.LEFT, 5)
	await _wait_frames(2)
	_check(ants[0].is_leading(), "The first of the column does not lead")
	var trail := ants[0].trail
	var shared := 0
	for ant in ants:
		if ant.trail == trail:
			shared += 1
	_check(shared == 5, "Only %d of 5 ants share the trail" % shared)
	var closest := INF
	var off_trail := 0
	var samples := 0
	for frame in 300:
		await physics_frame
		for i in range(1, ants.size()):
			var a := ants[i]
			if a.is_lost() or a._swarming:
				continue
			closest = minf(closest, a.global_position.distance_to(ants[i - 1].global_position))
			# A follower is on its trail: near the segment it walks.
			if a.trail.has_point(a.trail_index + 1):
				samples += 1
				var p := Geometry2D.get_closest_point_to_segment(a.global_position,
					a.trail.point(a.trail_index), a.trail.point(a.trail_index + 1))
				if p.distance_to(a.global_position) > 30.0:
					off_trail += 1
	var past := 0
	for ant in ants:
		if ant.global_position.x > 330.0:
			past += 1
	_check(past == 5, "Only %d of 5 ants came round the wall" % past)
	_check(off_trail <= samples / 20, "Followers off the trail %d of %d frames" % [off_trail, samples])
	_check(closest > ants[0].spacing * 0.45, "Followers bunched up to %d" % closest)


func _check_bite() -> void:
	_fresh_world()
	var player := _add_player(Vector2(30, 0))
	var ant := _add_ant(Vector2.ZERO)
	await _wait_frames(3)
	_check(ant.is_rearing(), "No rear up next to the player (state %d)" % ant._state)
	var full := player.health
	await _wait_frames(int(ant.rear_time * 60.0) - 6)
	_check(player.health == full, "Bitten while still rearing")
	await _wait_frames(10)
	_check(is_equal_approx(full - player.health, ant.bite_damage),
		"The bite took %.1f, not %.1f" % [full - player.health, ant.bite_damage])


func _check_dodge_and_hold() -> void:
	_fresh_world()
	var player := _add_player(Vector2(30, 0))
	var ant := _add_ant(Vector2.ZERO)
	await _wait_frames(3)
	var full := player.health
	await _place(player, Vector2(160, 0))
	await _wait_frames(int(ant.rear_time * 60.0))
	_check(player.health == full, "A step away did not dodge the bite")

	_fresh_world()
	player = _add_player(Vector2(30, 0))
	ant = _add_ant(Vector2.ZERO)
	await _wait_frames(3)
	full = player.health
	ant.apply_hold(1.0)
	await _wait_frames(int(ant.rear_time * 60.0) + 10)
	_check(player.health == full and not ant.is_rearing(), "Compression did not stop the bite")


func _check_rage() -> void:
	_fresh_world()
	var player := _add_player(Vector2(30, 0))
	var ant := _add_ant(Vector2.ZERO)
	NelvarAnt.enrage_all(5.0)
	var full := player.health
	await _wait_frames(int(ant.rage_rear_time * 60.0) + 10)
	_check(is_equal_approx(full - player.health, ant.bite_damage * ant.rage_damage),
		"An enraged bite took %.1f, not %.1f" % [full - player.health, ant.bite_damage * ant.rage_damage])


# A push scatters the column: the pushed ants run about lost, the trail is gone where they
# were, and before long they march on a trail again.
func _check_push() -> void:
	_fresh_world()
	# The leader reaches the player while the rest search: they look only while it lives.
	_add_player(Vector2(900, 0)).god_mode = true
	var ants := _add_column(Vector2(0, 0), Vector2.LEFT, 5)
	await _wait_frames(30)
	var spot := ants[2].global_position
	for i in [1, 2, 3]:
		ants[i].apply_knockback(Vector2.UP * 500.0)
	await _wait_frames(2)
	_check(ants[2].is_lost() and ants[2].trail == null, "A pushed ant kept the trail")
	_check(ants[0].trail.find(spot, 20.0) < 0, "The trail is not smudged where the push hit")
	await _wait_frames(30)
	var lost := 0
	for i in [1, 2, 3]:
		if ants[i].is_lost():
			lost += 1
	_check(lost == 3, "Scattered ants found the way at once (%d of 3 lost)" % lost)
	# The tail comes to the gap later and is lost then: time for it to search too.
	await _fast_wait(2.0 * (ants[0].lost_time.y + ants[0].search_time) + 0.5)
	var marching := 0
	var states := []
	for ant in ants:
		states.append(ant._state)
		if not ant.is_lost() and ant.trail != null:
			marching += 1
	_check(marching == 5, "Only %d of 5 ants back on a trail (states %s)" % [marching, states])


func _check_kill_share() -> void:
	_fresh_world()
	var player := _add_player(Vector2(900, 0))
	var before := player.level_kills
	var ants := _add_column(Vector2.ZERO, Vector2.LEFT, 3)
	await _wait_frames(2)
	ants[0].take_damage(NelvarEnemy.LETHAL_DAMAGE)
	ants[1].take_damage(NelvarEnemy.LETHAL_DAMAGE)
	_check(player.level_kills == before, "Two ants counted as a kill")
	ants[2].take_damage(NelvarEnemy.LETHAL_DAMAGE)
	_check(player.level_kills == before + 1, "Three ants did not count as one kill")


func _check_spawner() -> void:
	_fresh_world()
	var player := _add_player(Vector2(1000, 1000))
	var kind := NelvarEnemyKind.new()
	kind.scene = ANT_SCENE
	kind.group = Vector2i(4, 6)
	var spawner := NelvarEnemySpawner.new()
	spawner.enemy_kinds = [kind]
	spawner.player = player
	spawner.initial_count = 1
	spawner.spawn_area = Rect2(0, 0, 400, 400)
	spawner.min_distance_from_player = 0.0
	_world.add_child(spawner)
	await _wait_frames(2)
	var ants: Array[NelvarAnt] = []
	for child in spawner.get_children():
		if child is NelvarAnt:
			ants.append(child)
	_check(ants.size() >= 4 and ants.size() <= 6, "The spawner brought %d ants, not a column of 4–6" % ants.size())
	var leaders := 0
	var same := 0
	for ant in ants:
		if ant.is_leading():
			leaders += 1
		if ant.trail != null and ant.trail == ants[0].trail:
			same += 1
	_check(leaders == 1 and same == ants.size(), "Not one column: %d leaders, %d on the trail" % [leaders, same])
	spawner.set_process(false)


## On a late map the column the map calls in (spawn_group) is headed by a soldier, its only one.
func _check_soldier() -> void:
	_fresh_world()
	var player := _add_player(Vector2(1000, 1000))
	var kind := NelvarEnemyKind.new()
	kind.scene = ANT_SCENE
	kind.group = Vector2i(4, 4)
	var spawner := NelvarEnemySpawner.new()
	spawner.enemy_kinds = [kind]
	spawner.player = player
	spawner.auto_start = false
	spawner.location_number = 3
	spawner.spawn_area = Rect2(0, 0, 400, 400)
	spawner.min_distance_from_player = 0.0
	_world.add_child(spawner)
	var ants := spawner.spawn_group(kind)
	await _wait_frames(2)
	var soldiers := 0
	var head_ok := false
	for enemy in ants:
		var ant := enemy as NelvarAnt
		if ant.is_soldier():
			soldiers += 1
			head_ok = ant.is_leading() and ant.health == ant.soldier_health
	_check(ants.size() == 4 and soldiers == 1 and head_ok,
		"Late column of %d: %d soldiers, the soldier leads with its health %s" % [ants.size(), soldiers, head_ok])
