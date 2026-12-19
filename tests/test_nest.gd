extends "res://tests/support/nelvar_test.gd"
## Гнёзда (GDD §3.8): near a whole nest its kind weighs more and has room for more; a
## broken one's kind weighs less, near or far. Hit, the nest swells and lets out a few of its
## kind beside it; broken, it counts as five kills for the level and the adaptation, none
## for the Rejection. The forest puts one or two, each of another kind, far from the start
## and the lair, on open floor reached on foot, the ants' hill off the trails.
## Run: godot --headless --path . --script tests/test_nest.gd -- --seeds=3

const PLAYER_SCENE := preload("res://player/player.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/earth/hopper_earth.tscn")
## Physics frames that outlast the swell (NelvarNest.SWELL_TIME) at 60 a second.
const SWELL_FRAMES := 75
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_spawner()
	await _check_nest()
	await _check_shots()
	_check_thicket(maxi(1, arg_int("seeds", 3)))
	_finish("%d checks; a nest weighs its kind, defends itself and pays five kills, and the forest places them" % _checks)


func _kind() -> NelvarEnemyKind:
	var kind := NelvarEnemyKind.new()
	kind.scene = HOPPER_SCENE
	kind.max_alive = 3
	return kind


func _setup() -> Array:
	var player: NelvarPlayer = PLAYER_SCENE.instantiate()
	root.add_child(player)
	var spawner := NelvarEnemySpawner.new()
	spawner.auto_start = false
	spawner.player = player
	spawner.max_alive = 0
	root.add_child(spawner)
	var nest := NelvarNest.new()
	nest.kind = _kind()
	nest.spawner = spawner
	root.add_child(nest)
	nest.global_position = player.global_position + Vector2(200.0, 0.0)
	await process_frame
	return [player, spawner, nest]


func _check_spawner() -> void:
	var made := await _setup()
	var player: NelvarPlayer = made[0]
	var spawner: NelvarEnemySpawner = made[1]
	var nest: NelvarNest = made[2]
	var kind := nest.kind
	var other := NelvarEnemyKind.new()
	other.scene = preload("res://enemies/whistler/whistler.tscn")
	other.max_alive = 3
	var near := [spawner.nest_scale(kind), spawner.cap_of(kind), spawner.nest_scale(other)]
	nest.global_position = player.global_position + Vector2(spawner.nest_reach + 200.0, 0.0)
	var far := [spawner.nest_scale(kind), spawner.cap_of(kind)]
	nest.broken = true
	var broken := [spawner.nest_scale(kind), spawner.cap_of(kind)]
	nest.global_position = player.global_position + Vector2(200.0, 0.0)
	broken.append(spawner.nest_scale(kind))
	_check(near == [spawner.nest_weight, 3 + spawner.nest_cap, 1.0] and far == [1.0, 3]
		and broken == [spawner.broken_nest_weight, 3, spawner.broken_nest_weight],
		"Nest weights: near %s, far %s, broken %s" % [near, far, broken])
	for node: Node in [nest, spawner, player]:
		node.queue_free()
	await process_frame


func _check_nest() -> void:
	var made := await _setup()
	var player: NelvarPlayer = made[0]
	var spawner: NelvarEnemySpawner = made[1]
	var nest: NelvarNest = made[2]
	var kills: Array[bool] = []
	player.enemy_killed.connect(func() -> void: kills.append(player.kills_count_rejection))

	# The first hit: it swells, then its kind comes out beside it (none before the swell ends).
	nest.take_damage(1.0)
	var swelled := nest.swelling() and _hoppers() == 0
	await _frames(SWELL_FRAMES)
	var out := _hoppers()
	_check(swelled and out >= nest.release.x and not nest.swelling(),
		"The first hit let out %d (swelled first: %s)" % [out, swelled])

	# Broken: five kills, none of them toward the Rejection, and the body is gone.
	nest.take_damage(nest.max_health)
	await physics_frame
	_check(nest.broken and kills.size() == int(NelvarNest.REWARD_KILLS) and not kills.has(true)
		and nest.collision_layer == 0,
		"Breaking gave %d kills (toward the Rejection: %s), broken %s" % [kills.size(), kills, nest.broken])
	for enemy in get_nodes_in_group(&"enemies"):
		enemy.queue_free()
	for node: Node in [nest, spawner, player]:
		node.queue_free()
	# The break's sound would still play at the exit and leak.
	await _silence()


## The player's real shot lands on the nest's foot and on what is drawn of it above
## (hit_rect), and passes once it is broken.
func _check_shots() -> void:
	var world := Node2D.new()
	root.add_child(world)
	var nest := NelvarNest.new()
	nest.kind = _kind()
	nest.hit_rect = Rect2(-60.0, -150.0, 120.0, 150.0)
	world.add_child(nest)
	nest.global_position = Vector2(600.0, 400.0)
	await physics_frame
	var landed: Array[bool] = []
	for aim: Vector2 in [Vector2.ZERO, Vector2(0.0, -120.0)]:
		var before := nest.health
		await _shoot(world, nest.global_position + aim + Vector2(-300.0, 0.0), Vector2.RIGHT)
		landed.append(nest.health < before)
	nest.take_damage(nest.max_health * 10.0)
	await physics_frame
	await physics_frame
	var shot := await _shoot(world, nest.global_position + Vector2(-300.0, 0.0), Vector2.RIGHT)
	_check(landed == [true, true] and shot,
		"Shots on the nest: foot, look landed %s; one passed it broken: %s" % [landed, shot])
	world.queue_free()
	await _silence()


## A wind shot from `from` along `direction`; true if it is still flying after 40 frames.
func _shoot(world: Node2D, from: Vector2, direction: Vector2) -> bool:
	var shot := SHOT_SCENE.instantiate() as Node2D
	world.add_child(shot)
	shot.call("setup", 10.0, 1.0, 0)
	shot.call("launch", from, direction)
	for i in 30:
		await physics_frame
	return is_instance_valid(shot) and not shot.is_queued_for_deletion()


func _hoppers() -> int:
	return get_nodes_in_group(&"enemies").filter(func(enemy: Node) -> bool:
		return enemy.scene_file_path == HOPPER_SCENE.resource_path).size()


func _check_thicket(count: int) -> void:
	var config := NelvarThicketConfig.new()
	var generator := NelvarThicketGenerator.new()
	var wrong: Array[String] = []
	for index in count:
		var data := generator.generate(config, 20261127 + index * 7919)
		if data == null:
			wrong.append("no map")
			continue
		var why := ""
		if data.nests.size() < config.nests.x or data.nests.size() > config.nests.y:
			why = "%d nests" % data.nests.size()
		var kinds := {}
		var lair := data.beetle_lair
		for nest in data.nests:
			kinds[nest.kind] = true
			if nest.spot.distance_to(data.spawn_position) < config.nest_start_distance * 0.5 \
					or lair != null and nest.spot.distance_to(lair.spots[0]) < config.nest_lair_distance * 0.5:
				why = "near the start or the lair"
			var stand := nest.spot if not nest.bark.is_finite() else nest.spot + Vector2.DOWN * (nest.radius + 50.0)
			if data.water_at(stand, 0.0) or data.is_blocked(stand, NelvarPlayer.BODY_RADIUS):
				why = "nowhere to stand by it"
			if nest.kind == NelvarThicketData.Nest.Kind.ANTS and data.trail_clearance(nest.spot) < nest.radius:
				why = "the ants' hill on a trail"
		if kinds.size() != data.nests.size():
			why = "two of a kind"
		if why != "":
			wrong.append("%d (%s)" % [data.world_seed, why])
	_check(wrong.is_empty(), "Nests misplaced in the forest: %s" % ", ".join(wrong))


func _frames(frames: int) -> void:
	for i in frames:
		await physics_frame
