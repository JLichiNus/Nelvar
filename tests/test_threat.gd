extends "res://tests/support/enemy_test.gd"
## Threat steps (GDD §6.2, NelvarThreat): the step of a visit, the scaled counts, interval,
## caps and health, the kinds held back from the first map and the tempered share.
## Run: godot --headless --path . --script tests/test_threat.gd

const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const RUNNER_SCENE := preload("res://enemies/runner/runner.tscn")
const WHISTLER_SCENE := preload("res://enemies/whistler/whistler.tscn")
## Spawns rolled for the tempered share: enough that 50% does not come out 0% or 100%.
const TEMPER_ROLLS := 200


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_tables()
	_check_steps_of_visits()
	await _check_counts()
	await _check_late_kinds()
	await _check_health()
	await _check_tempered()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d threat checks; tables, visits, counts, late kinds, health, tempered." % _checks)


func _check_tables() -> void:
	_check(NelvarThreat.count(1, 25) == 20 and NelvarThreat.count(2, 25) == 25
		and NelvarThreat.count(3, 25) == 30 and NelvarThreat.count(4, 25) == 35, "Counts are not ×0.8/1/1.2/1.4")
	_check(NelvarThreat.count(1, 1) == 1, "A count of one scales to none")
	_check(NelvarThreat.cap(1, 3) == 2 and NelvarThreat.cap(4, 4) == 5 and NelvarThreat.cap(1, 1) == 1,
		"Kind caps are not rounded down to at least one")
	_check(NelvarThreat.cap(4, 0) == 0, "No cap got a cap")
	_check(is_equal_approx(NelvarThreat.interval(1, 2.5), 3.0) and is_equal_approx(NelvarThreat.interval(4, 2.5), 1.8),
		"Intervals are not 3.0 → 1.8 s for 2.5 s")
	_check(NelvarThreat.health(1) == 1.0 and NelvarThreat.health(4) == 1.75, "Health is not ×1 → ×1.75")
	_check(NelvarThreat.tempered_share(2) == 0.0 and NelvarThreat.tempered_share(3) == 0.25
		and NelvarThreat.tempered_share(4) == 0.5, "Tempered share is not 0/0/25/50%")
	_check(NelvarThreat.count(9, 25) == 35 and NelvarThreat.count(0, 25) == 20, "Out-of-range steps are not clamped")


## The step is the visit's number in the run plus one; past the fourth map it stays 4.
func _check_steps_of_visits() -> void:
	var run := NelvarRunState.create(7)
	var steps: Array[int] = []
	for i in 6:
		steps.append(NelvarThreat.of_visit(NelvarVisit.next(run, null)))
	_check(steps == [1, 2, 3, 4, 4, 4], "Steps of the run's visits: %s" % [steps])
	_check(NelvarThreat.of_visit(null) == 1, "No visit is not step 1")


func _spawner(step: int, kinds: Array[NelvarEnemyKind], initial := 0) -> NelvarEnemySpawner:
	var spawner := NelvarEnemySpawner.new()
	spawner.auto_start = false
	spawner.enemy_kinds = kinds
	spawner.initial_count = initial
	spawner.max_alive = 25
	spawner.min_distance_from_player = 0.0
	spawner.spawn_area = Rect2(-2000, -2000, 4000, 4000)
	spawner.threat = step
	spawner.rng.seed = 11
	_world.add_child(spawner)
	return spawner


func _kind(scene: PackedScene, cap := 0, min_threat := 1, tempered_move := false) -> NelvarEnemyKind:
	var kind := NelvarEnemyKind.new()
	kind.scene = scene
	kind.max_alive = cap
	kind.min_threat = min_threat
	kind.tempered_move = tempered_move
	return kind


func _enemies() -> Array[NelvarEnemy]:
	var found: Array[NelvarEnemy] = []
	for node in _world.find_children("*", "NelvarEnemy", true, false):
		found.append(node as NelvarEnemy)
	return found


func _clear() -> void:
	for enemy in _enemies():
		enemy.free()


## Step 1 starts with 20 of a map's 25 and holds at most 20; step 4 holds 35.
func _check_counts() -> void:
	for step: int in [1, 2, 4]:
		_fresh_world()
		var spawner := _spawner(step, [_kind(HOPPER_SCENE)], 25)
		spawner.start()
		_check(is_equal_approx(spawner._spawn_time_left, NelvarThreat.interval(step, 2.5)),
			"Step %d waits %.2f s, not the step's interval" % [step, spawner._spawn_time_left])
		await process_frame
		var expected := NelvarThreat.count(step, 25)
		_check(_enemies().size() == expected, "Step %d started with %d enemies, not %d" % [step, _enemies().size(), expected])
		for _i in 20:
			spawner._try_spawn()
		_check(_enemies().size() == expected, "Step %d holds %d at once, not %d" % [step, _enemies().size(), expected])
	# A kind's own cap scales too: Runners 4 → 2 at step 1.
	_fresh_world()
	var capped := _spawner(1, [_kind(RUNNER_SCENE, 3)])
	for _i in 20:
		capped._try_spawn()
	_check(_enemies().size() == 2, "Step 1 let %d Runners of cap 3 come, not 2" % _enemies().size())
	# Step 0 keeps the scene's numbers (the test arena).
	_fresh_world()
	var plain := _spawner(0, [_kind(HOPPER_SCENE)], 25)
	plain.start()
	await process_frame
	_check(_enemies().size() == 25, "Step 0 did not keep the scene's count")


## A heavy or a pusher (min_threat 2) does not come on the first map; with only such
## kinds, nothing comes (not enemy_scene in their place).
func _check_late_kinds() -> void:
	_fresh_world()
	var first := _spawner(1, [_kind(HOPPER_SCENE), _kind(WHISTLER_SCENE, 0, NelvarThreat.LATE_ROLES)])
	for _i in 30:
		first._try_spawn()
	_check(_enemies().all(func(e: NelvarEnemy) -> bool: return not e is NelvarWhistler),
		"A kind of step 2 came on the first map")
	_check(not _enemies().is_empty(), "Nothing came on the first map")
	_fresh_world()
	var only_late := _spawner(1, [_kind(WHISTLER_SCENE, 0, NelvarThreat.LATE_ROLES)])
	only_late.enemy_scene = HOPPER_SCENE
	for _i in 5:
		only_late._try_spawn()
	_check(_enemies().is_empty(), "With every kind held back, %d enemies came" % _enemies().size())
	_fresh_world()
	var second := _spawner(2, [_kind(WHISTLER_SCENE, 0, NelvarThreat.LATE_ROLES)])
	second._try_spawn()
	_check(_enemies().size() == 1, "A kind of step 2 did not come on step 2")
	await process_frame


func _check_health() -> void:
	_fresh_world()
	var base := (HOPPER_SCENE.instantiate() as NelvarEnemy)
	var scene_health := base.max_health
	base.free()
	var spawner := _spawner(3, [_kind(HOPPER_SCENE)])
	spawner._try_spawn()
	await process_frame
	var hopper := _enemies()[0]
	_check(is_equal_approx(hopper.max_health, scene_health * 1.45) and is_equal_approx(hopper.health, hopper.max_health),
		"Step 3 Hopper has %s/%s HP, not ×1.45 of %s" % [hopper.health, hopper.max_health, scene_health])


## Step 4 tempers about half of a kind with a tempered move, step 2 none, a kind without
## one never.
func _check_tempered() -> void:
	for case: Array in [[4, true, 0.35, 0.65], [3, true, 0.15, 0.35], [2, true, 0.0, 0.0], [4, false, 0.0, 0.0]]:
		_fresh_world()
		var spawner := _spawner(case[0], [_kind(HOPPER_SCENE, 0, 1, case[1])])
		spawner.max_alive = TEMPER_ROLLS
		var tempered := 0
		for _i in TEMPER_ROLLS:
			spawner._try_spawn()
		for enemy in _enemies():
			if enemy.tempered:
				tempered += 1
		var share := float(tempered) / maxf(_enemies().size(), 1.0)
		_check(_enemies().size() == TEMPER_ROLLS, "Step %d: %d of %d came" % [case[0], _enemies().size(), TEMPER_ROLLS])
		_check(share >= case[2] and share <= case[3],
			"Step %d, tempered move %s: %.0f%% tempered" % [case[0], case[1], share * 100.0])
		_clear()
	await process_frame
