extends "res://tests/support/enemy_test.gd"
## The Fire Giant, the volcano's mini-boss, in a bare world (a stand-in ground gives it lava
## to the right of a line): its art; touching it is safe; its health; the heap (the first hit
## doubled, it wakes); the fists (hot: the bigger circles and two blows in a row, the
## player on a locked circle is hurt, one who stepped off is not and gets no second blow, the
## last blow sticks); heat (the wave spends it, damage spends it, at 0 it
## cools and takes ×1.5); the cooled giant stands for cooled_time and bursts with steam, hot
## again with a lost boulder back (hurt in the ring, not out of it); compression in a row
## holds it ever less;
## the wave (the player shoved ~110 and not shoved again at once, a sidestep spares
## them, an enemy on the strip is hit); the throw (the circle follows the player and hurts
## them, at most two boulders off it); the boulders (broken or pushed into the lava: the giant
## loses 3%; sunk by itself: nothing; pulled back: it hurts the player on its way); the volley
## (a fan of shards, the middle one hurts the player); phase 2 (the eruption, lava does not
## hurt it, two boulders; the ring of shock hurts and shoves out); the dead end (it leaps to
## the player).
## Run: godot --headless --path . --script tests/test_fire_giant.gd

const GIANT_SCENE := preload("res://enemies/fire_giant/fire_giant.tscn")
const BOULDER_SCENE := preload("res://enemies/fire_giant/giant_boulder.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const State := NelvarFireGiant.State
var _ticks := float(Engine.physics_ticks_per_second)


## Firm ground left of `lava_x`, lava right of it (NelvarGround's questions, as the volcano
## answers them).
class LavaGround extends NelvarGround:
	var lava_x := 100000.0

	func fall_at(point: Vector2) -> int:
		return 2 if point.x > lava_x + DROP_MARGIN else NO_DROP

	func is_safe_landing(point: Vector2) -> bool:
		return point.x < lava_x - 22.0

	func can_spawn_at(point: Vector2, radius: float) -> bool:
		return point.x < lava_x - radius

	func swim_depth(point: Vector2) -> float:
		return point.x - lava_x

	func can_swim_at(point: Vector2, radius: float) -> bool:
		return swim_depth(point) >= radius

	func nearest_drop(point: Vector2, reach: float) -> Vector2:
		if point.x > lava_x + DROP_MARGIN:
			return point
		return Vector2(lava_x + DROP_MARGIN + 1.0, point.y) if lava_x - point.x <= reach else Vector2.INF


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	_check_health()
	await _check_touch()
	await _check_heap()
	await _check_fists(false)
	await _check_fists(true)
	await _check_heat()
	await _check_rekindle()
	await _check_steam_ring()
	await _check_hold_fade()
	await _check_wave(false)
	await _check_wave(true)
	await _check_throw()
	await _check_volley()
	await _check_boulders()
	await _check_pull()
	await _check_phase()
	await _check_ring()
	await _check_dead_end()
	if is_instance_valid(_world):
		_world.free()
	NelvarFireGiantArt.stop_warming()
	_finish("%d fire giant checks; art, touch, health, heap, fists, heat, cooled, steam, wave, throw, volley, boulders, phase, ring, dead end." % _checks)


## A giant at `at` looking along `angle`, in its fight with every attack waiting.
func _add_giant(at: Vector2, angle: float, ground: NelvarGround = null) -> NelvarFireGiant:
	var giant := GIANT_SCENE.instantiate() as NelvarFireGiant
	giant.position = at
	giant.location_number = 1
	giant.ground = ground
	_world.add_child(giant)
	giant._facing = angle
	giant.begin_fight()
	giant._enter(State.FIGHT)
	giant._fist_cooldown_left = 100.0
	giant._wave_cooldown_left = 100.0
	giant._throw_cooldown_left = 100.0
	giant._volley_cooldown_left = 100.0
	giant._gap_left = 0.0
	return giant


func _scene(player_at: Vector2, ground: NelvarGround = null) -> Array:
	_fresh_world()
	var player := _add_player(player_at)
	var giant := _add_giant(Vector2.ZERO, 0.0, ground)
	await _wait_frames(2)
	return [player, giant]


func _until(giant: NelvarFireGiant, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(giant) or giant.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(giant) and giant.state() == state


func _check_art() -> void:
	_fresh_world()
	var giant := GIANT_SCENE.instantiate() as NelvarFireGiant
	_world.add_child(giant)
	NelvarFireGiantArt.stop_warming()
	var look := NelvarFireGiantArt.look_of(giant)
	var started := Time.get_ticks_msec()
	var seen := {}
	var empty := 0
	var poses := [NelvarFireGiant.Pose.HEAP_0, NelvarFireGiant.Pose.STAND, NelvarFireGiant.Pose.FISTS_UP,
		NelvarFireGiant.Pose.SCOOP, NelvarFireGiant.Pose.THROW_UP, NelvarFireGiant.Pose.DEATH_2]
	var seams := 0
	for pose: int in poses:
		for painted in [0, 4, 8]:
			var made := NelvarFireGiantArt.paint(look, pose, painted)
			var image: Image = made[0]
			if image == null or image.is_invisible():
				empty += 1
			else:
				seen[image.get_data()] = true
			var mask: Image = made[1]
			for y in range(0, mask.get_height(), 2):
				for x in range(0, mask.get_width(), 2):
					if mask.get_pixel(x, y).r > 0.5:
						seams += 1
	var count := poses.size() * 3
	var each := (Time.get_ticks_msec() - started) / float(count)
	print("Fire giant art: %.0f ms an image, the whole set ~%.1f s" % [each,
		each * NelvarFireGiant.Pose.size() * NelvarFireGiantArt.PAINTED / 1000.0])
	_check(empty == 0 and seen.size() == count and seams > count * 10,
		"Art: %d empty, %d unique of %d, %d seam texels" % [empty, seen.size(), count, seams])


func _check_health() -> void:
	_fresh_world()
	var giant := GIANT_SCENE.instantiate() as NelvarFireGiant
	giant.location_number = 1
	_world.add_child(giant)
	_check(is_equal_approx(giant.max_health, 9000.0), "Health on the first map: %.0f, not 9000" % giant.max_health)


func _check_touch() -> void:
	var made: Array = await _scene(Vector2(-70, 0))
	var player: NelvarPlayer = made[0]
	var health := player.health
	await _wait_frames(60)
	_check(player.health == health, "Touching it the player lost %.0f" % (health - player.health))


## The first hit on the heap is doubled and wakes it; the next is not.
func _check_heap() -> void:
	_fresh_world()
	_add_player(Vector2(2000, 0))
	var giant := GIANT_SCENE.instantiate() as NelvarFireGiant
	giant.location_number = 1
	_world.add_child(giant)
	await _wait_frames(2)
	var heap := giant.state() == State.HEAP
	var before := giant.health
	giant.take_damage(100.0)
	var first := before - giant.health
	var woke := giant.state() == State.WAKE
	before = giant.health
	giant.take_damage(100.0)
	_check(heap and woke and is_equal_approx(first, 200.0) and is_equal_approx(before - giant.health, 100.0),
		"Heap %s, woke %s, the first hit took %.0f, the second %.0f" % [heap, woke, first, before - giant.health])


## The player 120 ahead; `step_off`: they leave the circles once they lock.
func _check_fists(step_off: bool) -> void:
	var made: Array = await _scene(Vector2(120, 0))
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	giant._fist_cooldown_left = 0.0
	var context := "Fists (stepped off): " if step_off else "Fists: "
	if not await _until(giant, State.FISTS_UP, 30):
		_check(false, context + "it never raised them (state %d)" % giant.state())
		return
	var radius := giant.fist_mark().radius
	var health := player.health
	var moved := false
	var blows := 0
	var stuck := 0
	var was := giant.state()
	for i in 300:
		await _wait_frames(1)
		if step_off and not moved and giant.fist_mark().is_locked():
			moved = true
			player.global_position = Vector2(120, 300)
		var now := giant.state()
		if now == State.FISTS_STUCK and was != State.FISTS_STUCK:
			blows += 1
			stuck = 0
		if now == State.FISTS_STUCK:
			stuck += 1
		if was == State.FISTS_STUCK and now != State.FISTS_STUCK and now != State.FISTS_UP:
			break
		was = now
	if step_off:
		_check(moved and player.health == health and blows == 1,
			context + "moved %s, the player lost %.0f, %d blows" % [moved, health - player.health, blows])
	else:
		# The second blow comes within the player's invulnerability after the first.
		_check(is_equal_approx(radius, giant.fist_hot_radius) and blows == giant.fist_combo
			and is_equal_approx(health - player.health, giant.fist_damage) and absf(stuck / _ticks - giant.fist_stuck) < 0.1,
			context + "circles %.0f, %d blows, the player lost %.0f, stuck %.2f s" % [radius, blows, health - player.health, stuck / _ticks])


## The wave spends 35, 5% of its health 10; at 0 it cools and takes ×1.5.
func _check_heat() -> void:
	var made: Array = await _scene(Vector2(-2000, 0))
	var giant: NelvarFireGiant = made[1]
	giant._spend_heat(giant.wave_heat)
	var after_wave := giant.heat
	giant.take_damage(giant.max_health * 0.05)
	var after_hit := giant.heat
	giant._spend_heat(giant.heat)
	var cooling := giant.state() == State.COOLING
	await _until(giant, State.COOLED, 90)
	var before := giant.health
	giant.take_damage(100.0)
	_check(is_equal_approx(after_wave, 65.0) and is_equal_approx(after_hit, 55.0) and cooling
		and giant.state() == State.COOLED and is_equal_approx(before - giant.health, 150.0),
		"Heat: %.0f after the wave, %.0f after 5%%; cooling %s, state %d, a hit of 100 took %.0f" % [
		after_wave, after_hit, cooling, giant.state(), before - giant.health])


## Cooled, it stands where it is for cooled_time, then bursts with steam: hot again, a lost
## boulder back on its body.
func _check_rekindle() -> void:
	var made: Array = await _scene(Vector2(-1500, 0))
	var giant: NelvarFireGiant = made[1]
	giant.cooled_time = 1.0
	giant._slots[0] = false
	var from := giant.global_position
	giant._start_cooling()
	var frames := 0
	while giant.state() != State.STEAM and frames < 300:
		await _wait_frames(1)
		frames += 1
	var took := frames / _ticks
	var expected := giant.cooling_time + giant.cooled_time
	_check(giant.state() == State.STEAM and absf(took - expected) < 0.1 and is_equal_approx(giant.heat, giant.heat_max)
		and giant.slots_left() == NelvarFireGiant.SLOTS and giant.global_position.distance_to(from) < 5.0,
		"Cooled: state %d after %.2f s (%.2f), heat %.0f, slots %d, moved %.0f" % [giant.state(), took, expected,
		giant.heat, giant.slots_left(), giant.global_position.distance_to(from)])


## The burst of steam hurts in its ring, not out of it.
func _check_steam_ring() -> void:
	for inside: bool in [true, false]:
		var made: Array = await _scene(Vector2(60, 0) if inside else Vector2(220, 0))
		var player: NelvarPlayer = made[0]
		var giant: NelvarFireGiant = made[1]
		giant._cooled = true
		giant.heat = 0.0
		giant._rekindle()
		var health := player.health
		await _until(giant, State.FIGHT, 60)
		var lost := health - player.health
		_check(is_equal_approx(lost, giant.steam_damage if inside else 0.0),
			"Steam with the player %s the ring: they lost %.0f" % ["in" if inside else "out of", lost])


## Compression in a row: 3 s, 1.5 s, 0.75 s, then not at all.
func _check_hold_fade() -> void:
	var made: Array = await _scene(Vector2(-2000, 0))
	var giant: NelvarFireGiant = made[1]
	var held: Array[float] = []
	for i in 4:
		giant._squeeze_left = 0.0
		giant._hold_left = 0.0
		giant.apply_hold(3.0)
		held.append(giant._hold_left)
	_check(held == [3.0, 1.5, 0.75, 0.0], "Compression in a row held it %s" % [held])


## The player 300 ahead, lava 400 to the right: it stands with the lava behind them and the
## wave shoves them ~110 along it. `step_off`: they step aside once the strip locks.
func _check_wave(step_off: bool) -> void:
	var lava := LavaGround.new()
	lava.lava_x = 420.0
	var made: Array = await _scene(Vector2(300, 0), lava)
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	var hopper := HOPPER_SCENE.instantiate() as NelvarEnemy
	hopper.position = Vector2(200, 30)
	_world.add_child(hopper)
	hopper.set_physics_process(false)
	giant._wave_cooldown_left = 0.0
	var context := "Wave (stepped off): " if step_off else "Wave: "
	if not await _until(giant, State.WAVE_WINDUP, 200):
		_check(false, context + "it never wound up (state %d)" % giant.state())
		return
	var stood := giant.global_position
	var health := player.health
	var hopper_health := hopper.health
	var moved := false
	var from := player.global_position
	for i in 120:
		await _wait_frames(1)
		if step_off and not moved and giant.wave_mark().is_locked():
			moved = true
			player.global_position = Vector2(300, 120)
			from = player.global_position
		if giant.state() != State.WAVE_WINDUP and giant.state() != State.WAVE:
			break
	await _wait_frames(30)
	var pushed := player.global_position.x - from.x
	if step_off:
		_check(moved and player.health == health and absf(pushed) < 5.0,
			context + "moved %s, the player lost %.0f, shoved %.0f" % [moved, health - player.health, pushed])
	else:
		var again := player.shove(Vector2(600, 0), 0.3)
		_check(stood.x < 120.0 and is_equal_approx(health - player.health, giant.wave_damage) and absf(pushed - giant.wave_shove) < 30.0
			and not again and hopper.health < hopper_health,
			context + "stood at %s, the player lost %.0f, shoved %.0f, shoved again %s, the hopper lost %.0f" % [
			stood.round(), health - player.health, pushed, again, hopper_health - hopper.health])


## The player 600 ahead: the circle follows them and hurts them; no more than two off it.
func _check_throw() -> void:
	var made: Array = await _scene(Vector2(600, 0))
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	giant._throw_cooldown_left = 0.0
	if not await _until(giant, State.THROW_WINDUP, 60):
		_check(false, "Throw: it never wound up (state %d)" % giant.state())
		return
	var boulder: NelvarGiantBoulder = giant.boulders()[0]
	player.global_position = Vector2(600, 90)
	var health := player.health
	for i in 150:
		await _wait_frames(1)
		player.global_position = Vector2(600, 90)
		if boulder.is_resting():
			break
	var followed := boulder.landing_point().distance_to(Vector2(600, 90)) < 30.0
	giant._enter(State.FIGHT)
	giant._start_throw()
	giant._throw()
	var two := giant.boulders().size() == 2 and not giant._can_throw()
	_check(followed and boulder.is_resting() and is_equal_approx(health - player.health, giant.throw_damage) and two,
		"Throw: the circle followed %s, lying %s, the player lost %.0f, two out and no more %s" % [
		followed, boulder.is_resting(), health - player.health, two])


## A boulder lying at `at`, its giant's slot taken.
## The volley: a fan of volley_count shards; the middle one lands on the player.
func _check_volley() -> void:
	var made: Array = await _scene(Vector2(400, 0))
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	giant._volley_cooldown_left = 0.0
	if not await _until(giant, State.VOLLEY, 90):
		_check(false, "Volley: it never threw (state %d)" % giant.state())
		return
	var count := giant.shards().size()
	var health := player.health
	for i in 120:
		await _wait_frames(1)
		if giant.shards().is_empty():
			break
	_check(count == giant.volley_count and giant.shards().is_empty() and is_equal_approx(health - player.health, giant.shard_damage),
		"Volley: %d shards, all down %s, the player lost %.0f" % [count, giant.shards().is_empty(), health - player.health])


func _lay_boulder(giant: NelvarFireGiant, at: Vector2) -> NelvarGiantBoulder:
	var slot := giant._slots.find(true)
	giant._slots[slot] = false
	var boulder := BOULDER_SCENE.instantiate() as NelvarGiantBoulder
	boulder.giant = giant
	boulder.slot = slot
	boulder.ground = giant.ground
	boulder.position = at
	_world.add_child(boulder)
	giant._boulders.append(boulder)
	boulder.prepare(null, 0.0, null)
	boulder._target = at
	boulder.launch(at, 0.1, 0.0)
	await _wait_frames(12)
	return boulder


## Broken by damage or pushed into the lava: the giant loses 3%; sunk by itself: nothing.
func _check_boulders() -> void:
	var lava := LavaGround.new()
	lava.lava_x = 600.0
	var made: Array = await _scene(Vector2(-2000, 0), lava)
	var giant: NelvarFireGiant = made[1]
	giant.heat = 1000000.0
	var share := giant.max_health * giant.boulder_share
	var broken := await _lay_boulder(giant, Vector2(300, 0))
	var before := giant.health
	broken.take_damage(1000.0)
	var lost_broken := before - giant.health
	var pushed := await _lay_boulder(giant, Vector2(560, 200))
	before = giant.health
	pushed.apply_knockback(Vector2(700, 0))
	await _wait_frames(20)
	pushed.fall()
	var lost_pushed := before - giant.health
	var sunk := await _lay_boulder(giant, Vector2(560, -200))
	before = giant.health
	sunk.fall()
	var lost_sunk := before - giant.health
	_check(is_equal_approx(lost_broken, share) and is_equal_approx(lost_pushed, share) and lost_sunk == 0.0
		and giant.slots_left() == 1,
		"Boulders: broken took %.0f, pushed in %.0f, sunk %.0f (not %.0f), slots left %d" % [
		lost_broken, lost_pushed, lost_sunk, share, giant.slots_left()])


## Pulled back, it rolls to the giant hurting the player on its way, and sits on it again.
func _check_pull() -> void:
	var made: Array = await _scene(Vector2(220, 0))
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	var boulder := await _lay_boulder(giant, Vector2(500, 0))
	var health := player.health
	giant._start_pull(boulder)
	for i in 180:
		await _wait_frames(1)
		player.global_position = Vector2(220, 0)
		if not is_instance_valid(boulder):
			break
	_check(not is_instance_valid(boulder) and giant.slots_left() == NelvarFireGiant.SLOTS
		and is_equal_approx(health - player.health, giant.boulder_damage),
		"Pull: back home %s, slots %d, the player lost %.0f" % [not is_instance_valid(boulder), giant.slots_left(), health - player.health])


## Half its health: the eruption; the lava does not hurt it; two boulders at once.
func _check_phase() -> void:
	var lava := LavaGround.new()
	lava.lava_x = -100.0
	var made: Array = await _scene(Vector2(-2000, 0), lava)
	var giant: NelvarFireGiant = made[1]
	var phases: Array[int] = []
	giant.phase_changed.connect(func(phase: int) -> void: phases.append(phase))
	giant.take_damage(giant.max_health * 0.5 + 1.0)
	var erupting := giant.state() == State.ERUPT
	var before := giant.health
	giant.fall()
	var unhurt := giant.health == before
	await _until(giant, State.FIGHT, 120)
	giant._start_throw()
	_check(phases == [1] and erupting and unhurt and giant._throwing.size() == 2,
		"Phase 2: phases %s, erupting %s, unhurt in the lava %s, %d boulders" % [phases, erupting, unhurt, giant._throwing.size()])


## The ring of shock: it runs out over the player, hurts them once and shoves them out.
func _check_ring() -> void:
	var made: Array = await _scene(Vector2(200, 0))
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	giant._fist_cooldown_left = 100.0
	var health := player.health
	giant._start_ring(Vector2.ZERO, giant.fist_hot_radius)
	await _wait_frames(int(_ticks * giant.ring_reach / giant.ring_speed) + 5)
	_check(is_equal_approx(health - player.health, giant.ring_damage) and player.global_position.x > 220.0 \
		and not giant.ring_mark().is_shown(),
		"Ring: the player lost %.0f, at x %.0f, the ring gone %s" % [health - player.health, player.global_position.x,
		not giant.ring_mark().is_shown()])


## The player across the lava: it cannot get to them, and leaps.
func _check_dead_end() -> void:
	var lava := LavaGround.new()
	lava.lava_x = 300.0
	var made: Array = await _scene(Vector2(1000, 0), lava)
	var player: NelvarPlayer = made[0]
	var giant: NelvarFireGiant = made[1]
	giant.unreachable_time = 1.0
	var leapt := false
	for i in 400:
		await _wait_frames(1)
		if giant.state() == State.LEAP_LAND:
			leapt = true
			break
	_check(leapt and giant.global_position.distance_to(player.global_position) < 220.0,
		"Walled off by the lava it never leapt to the player (state %d, %.0f from them)" % [
		giant.state(), giant.global_position.distance_to(player.global_position)])
