extends "res://tests/support/enemy_test.gd"
## The Sky Jelly, the air islands' mini-boss, in a bare world (a stand-in ground of land
## rectangles with the sky round them): its art; touching it is safe; its health; grazing (a hit
## takes nothing, it wakes); flying a hit takes nothing, the Flame Swipe reaches it only low; its
## bubbles (a shot bursts none; it lets one go at a time, a step lower each, the
## orb flies after the player and hurts them, a real wind shot kills it, the next one follows;
## the last one let go it stays up till that one is killed, then lies low taking full hits); the lash (on the
## locked strip hurt, a step off after the lock spares, an enemy on it hurt); the rain (a drop
## hurts, a puddle burns, it stays up after); the grab (by a brink thrown over the sky, far from
## one set down unhurt, a step out of the ring, flight and a shove spare); compression (flying
## it slips out, deflated it is held); a push (breaks off the lift; over the sky it flies back, not attacking); phase 2
## (the crack, three tentacles, a tentacle dies in a fall); the dead end (it flies to the
## player's island).
## Run: godot --headless --path . --script tests/test_sky_jelly.gd

const JELLY_SCENE := preload("res://enemies/sky_jelly/sky_jelly.tscn")
const RUNNER_SCENE := preload("res://enemies/runner/runner.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
const State := NelvarSkyJelly.State
const ATTACKS: Array[State] = [State.LIFT, State.LASH, State.SQUEEZE, State.RAIN, State.HOVER, State.GRAB, State.CARRY]


## Land rectangles (islands, by their index), the sky round them.
class SkyGround extends NelvarGround:
	var lands: Array[Rect2] = []

	func _init(rects: Array[Rect2]) -> void:
		lands = rects

	func island_at(point: Vector2) -> int:
		for i in lands.size():
			if lands[i].has_point(point):
				return i
		return -1

	func fall_at(point: Vector2) -> int:
		return NO_DROP if island_at(point) >= 0 else 1

	func is_safe_landing(point: Vector2) -> bool:
		return island_at(point) >= 0

	func can_spawn_at(point: Vector2, _radius: float) -> bool:
		return island_at(point) >= 0

	func sky_gap(point: Vector2, reach: float) -> float:
		if island_at(point) >= 0:
			return 0.0
		var border := nearest_drop(point, reach)
		return reach if border == Vector2.INF else point.distance_to(border)

	func nearest_drop(point: Vector2, reach: float) -> Vector2:
		var best := Vector2.INF
		for rect in lands:
			var edge: Vector2
			if rect.has_point(point):
				var sides := [Vector2(rect.position.x, point.y), Vector2(rect.end.x, point.y),
					Vector2(point.x, rect.position.y), Vector2(point.x, rect.end.y)]
				edge = sides[0]
				for side: Vector2 in sides:
					if side.distance_to(point) < edge.distance_to(point):
						edge = side
			else:
				edge = point.clamp(rect.position, rect.end)
			if edge.distance_to(point) <= reach and (best == Vector2.INF or edge.distance_to(point) < best.distance_to(point)):
				best = edge
		return best


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	_check_health()
	await _check_touch()
	await _check_wake()
	await _check_flying()
	await _check_swipe()
	await _check_orbs()
	await _check_last_orb()
	await _check_lash(false)
	await _check_lash(true)
	await _check_rain()
	await _check_puddle()
	await _check_grab_edge()
	await _check_grab_far()
	await _check_grab_dodges()
	await _check_hold()
	await _check_push()
	await _check_sky()
	await _check_phase()
	await _check_dead_end()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d sky jelly checks; art, touch, health, wake, flying, swipe, orbs, last orb, lash, rain, puddle, grab, hold, push, sky, phase, dead end." % _checks)


## A jelly at `at` in its fight, every attack waiting but those in `ready` (lash, rain, grab,
## orb).
func _add_jelly(at: Vector2, ground: NelvarGround = null, ready: Array[String] = []) -> NelvarSkyJelly:
	var jelly := JELLY_SCENE.instantiate() as NelvarSkyJelly
	jelly.position = at
	jelly.location_number = 1
	jelly.ground = ground
	_world.add_child(jelly)
	jelly.begin_fight()
	jelly._gap_left = 0.0
	jelly._fight_time = 100.0
	jelly._lash_cooldown_left = 0.0 if ready.has("lash") else 1000.0
	jelly._rain_cooldown_left = 0.0 if ready.has("rain") else 1000.0
	jelly._grab_cooldown_left = 0.0 if ready.has("grab") else 1000.0
	jelly._orb_left = 0.0 if ready.has("orb") else 1000.0
	return jelly


## A world with the player at `player_at` and a jelly at `jelly_at`.
func _scene(player_at: Vector2, jelly_at: Vector2, ground: NelvarGround = null, ready: Array[String] = []) -> Array:
	_fresh_world()
	var player := _add_player(player_at)
	var jelly := _add_jelly(jelly_at, ground, ready)
	await _wait_frames(2)
	return [player, jelly]


func _until(jelly: NelvarSkyJelly, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(jelly) or jelly.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(jelly) and jelly.state() == state


func _check_art() -> void:
	_fresh_world()
	var jelly := JELLY_SCENE.instantiate() as NelvarSkyJelly
	_world.add_child(jelly)
	var look := NelvarSkyJellyArt.look_of(jelly)
	var seen := {}
	var empty := 0
	for pose: int in NelvarSkyJelly.Pose.values():
		var image: Image = NelvarSkyJellyArt.paint(look, pose)[0]
		if image.is_invisible():
			empty += 1
		seen[image.get_data()] = true
	var count := NelvarSkyJelly.Pose.size()
	_check(empty == 0 and seen.size() == count, "Art: %d empty, %d unique of %d" % [empty, seen.size(), count])


func _check_health() -> void:
	_fresh_world()
	var jelly := JELLY_SCENE.instantiate() as NelvarSkyJelly
	jelly.location_number = 1
	_world.add_child(jelly)
	_check(is_equal_approx(jelly.max_health, 4500.0), "Health on the first map: %.0f, not 4500" % jelly.max_health)


func _check_touch() -> void:
	var made: Array = await _scene(Vector2.ZERO, Vector2.ZERO)
	var player: NelvarPlayer = made[0]
	var health := player.health
	await _wait_frames(60)
	_check(player.health == health, "Under the dome the player lost %.0f" % (health - player.health))


## Grazing, a hit takes nothing and wakes it.
func _check_wake() -> void:
	_fresh_world()
	_add_player(Vector2(3000, 0))
	var jelly := JELLY_SCENE.instantiate() as NelvarSkyJelly
	jelly.location_number = 1
	jelly.lair_clearing = Vector2.ZERO
	_world.add_child(jelly)
	await _wait_frames(2)
	var grazing := jelly.state() == State.GRAZE
	var before := jelly.health
	jelly.take_damage(100.0)
	_check(grazing and jelly.health == before and jelly.state() == State.WAKE,
		"Grazing %s: a hit took %.0f (not 0), state %s" % [grazing, before - jelly.health, State.keys()[jelly.state()]])


## Flying, its bubbles not all let go, a hit takes nothing (low over the grass too).
func _check_flying() -> void:
	var made: Array = await _scene(Vector2(0, 250), Vector2.ZERO)
	var jelly: NelvarSkyJelly = made[1]
	for i in NelvarSkyJelly.BUBBLES - 1:
		jelly._bubbles[i] = NelvarSkyJelly.Bubble.EMPTY
	await _wait_frames(60)
	var before := jelly.health
	jelly.take_damage(100.0, Vector2(0, 250))
	_check(jelly.health == before, "Flying (%.0f, %d lit) a hit took %.0f, not 0" % [
		jelly.height(), jelly.lit(), before - jelly.health])


## The Flame Swipe does not reach it high, does low.
func _check_swipe() -> void:
	var hits: Array[float] = []
	for low in [false, true]:
		var made: Array = await _scene(Vector2(0, 600), Vector2.ZERO)
		var jelly: NelvarSkyJelly = made[1]
		if low:
			jelly._enter(State.LOW, 100.0)
			jelly._height = jelly.low_height
			jelly._place_hurtbox()
		await _wait_frames(2)
		var before := jelly.health
		var swipe := NelvarFlameSwipe.new()
		_world.add_child(swipe)
		var origin := jelly.body_position() + Vector2(0, 70)
		swipe.strike(null, origin, 0.0, Vector2.UP, 1, 50.0)
		await _wait_frames(2)
		hits.append(before - jelly.health)
	_check(hits[0] == 0.0 and hits[1] > 0.0, "The Flame Swipe took %.0f high (not 0) and %.0f low (not more)" % hits)


## A shot bursts no bubble; it lets one go, a step lower, and no other while that one flies;
## a real wind shot kills it once it is down; the next one flies after the player and hurts
## them.
func _check_orbs() -> void:
	var made: Array = await _scene(Vector2(0, 400), Vector2.ZERO, null, ["orb"])
	var player: NelvarPlayer = made[0]
	var jelly: NelvarSkyJelly = made[1]
	var aim := jelly.bubble_points()[0]
	jelly.take_shot(10.0, aim + Vector2(0, 200), Vector2.UP)
	await _wait_frames(2)
	var first := jelly.orb()
	var let_go := first != null
	var stepped := jelly.lit() == NelvarSkyJelly.BUBBLES - 1 and is_equal_approx(jelly.rise_height - jelly.target_height(), jelly.step_height)
	await _wait_frames(60)
	var one_at_a_time := jelly.lit() == NelvarSkyJelly.BUBBLES - 1
	var killed := false
	if let_go:
		var shot := SHOT_SCENE.instantiate() as NelvarWindProjectile
		_world.add_child(shot)
		shot.damage = 100.0
		shot.launch(first.global_position + Vector2(0, 120.0 - first.height()), Vector2.UP)
		await _wait_frames(20)
		killed = not is_instance_valid(first)
	var before := player.health
	var second: NelvarJellyOrb
	for i in 180:
		second = jelly.orb()
		if second != null:
			break
		await _wait_frames(1)
	for i in 300:
		if not is_instance_valid(second):
			break
		await _wait_frames(1)
	var hurt := before - player.health
	_check(let_go and stepped and one_at_a_time and killed and is_equal_approx(hurt, jelly.orb_damage),
		"Let go %s, a step down %s; one at a time %s; a shot killed it %s; the next hurt the player %.0f, not %.0f" % [
		let_go, stepped, one_at_a_time, killed, hurt, jelly.orb_damage])


## The last bubble let go, it stays up while that one flies; killed, the gas is out: it lies
## low and a hit passes whole.
func _check_last_orb() -> void:
	var made: Array = await _scene(Vector2(0, 400), Vector2.ZERO)
	var jelly: NelvarSkyJelly = made[1]
	for i in NelvarSkyJelly.BUBBLES - 1:
		jelly._bubbles[i] = NelvarSkyJelly.Bubble.EMPTY
	jelly._orb_left = 0.0
	await _wait_frames(60)
	var orb := jelly.orb()
	var up := orb != null and not jelly.is_deflated()
	if orb != null:
		orb.take_damage(100.0)
	await _until(jelly, State.LOW, 90)
	await _wait_frames(30)
	var low := jelly.state() == State.LOW and not jelly.is_overhead()
	var before := jelly.health
	jelly.take_damage(100.0)
	_check(up and low and is_equal_approx(before - jelly.health, 100.0),
		"The last one flying it stayed up %s; killed, it lay low %s (%s, %.0f); a hit took %.0f, not 100" % [
		up, low, State.keys()[jelly.state()], jelly.height(), before - jelly.health])


## The player on the locked strip is hurt (and an enemy on it), or spared by a step aside after
## the lock.
func _check_lash(step_aside: bool) -> void:
	var made: Array = await _scene(Vector2(0, 250), Vector2.ZERO, null, ["lash"])
	var player: NelvarPlayer = made[0]
	var jelly: NelvarSkyJelly = made[1]
	var runner := RUNNER_SCENE.instantiate() as NelvarEnemy
	runner.position = Vector2(0, 150)
	runner.process_mode = Node.PROCESS_MODE_DISABLED
	_world.add_child(runner)
	var lifted := await _until(jelly, State.LIFT, 30)
	var health := player.health
	for i in 60:
		if jelly.lash_mark().is_locked():
			break
		await _wait_frames(1)
	if step_aside:
		player.global_position += Vector2(90, 0)
	var runner_health := runner.health
	await _until(jelly, State.LASH, 40)
	await _wait_frames(2)
	var hurt := player.health < health
	if step_aside:
		_check(lifted and not hurt, "A step off the locked strip: lifted %s, hurt %s" % [lifted, hurt])
	else:
		_check(lifted and hurt and runner.health < runner_health,
			"On the strip: lifted %s, the player hurt %s, the enemy hurt %s" % [lifted, hurt, runner.health < runner_health])


## A drop into the player's circle hurts them; after the rain the jelly stays up, its bubbles lit.
func _check_rain() -> void:
	var made: Array = await _scene(Vector2(0, 250), Vector2.ZERO)
	var player: NelvarPlayer = made[0]
	var jelly: NelvarSkyJelly = made[1]
	jelly.drops = 1
	jelly.drops_near = 1
	jelly._rain_cooldown_left = 0.0
	var squeezed := await _until(jelly, State.SQUEEZE, 30)
	var marks := jelly.drop_marks()
	if marks.size() == 1:
		player.global_position = marks[0].point()
	var health := player.health
	await _until(jelly, State.FIGHT, 120)
	var hurt := player.health < health
	await _wait_frames(60)
	_check(squeezed and marks.size() == 1 and hurt and jelly.is_overhead() and jelly.lit() == NelvarSkyJelly.BUBBLES,
		"The rain: squeezed %s, %d marks, the player hurt %s, up after it %s (%.0f, %d lit)" % [
		squeezed, marks.size(), hurt, jelly.is_overhead(), jelly.height(), jelly.lit()])


func _check_puddle() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	await _wait_frames(2)
	var health := player.health
	NelvarStingPuddle.spawn(_world, Vector2.ZERO, 34.0, 4.0, 6.0, 0.5)
	await _wait_frames(70)
	_check(player.health < health, "A puddle did not burn the player in it")


## Grabbed and carried: [grabbed, where the player stands after, health lost].
func _grab(ground: SkyGround) -> Array:
	var made: Array = await _scene(Vector2(200, 0), Vector2.ZERO, ground, ["grab"])
	var player: NelvarPlayer = made[0]
	var jelly: NelvarSkyJelly = made[1]
	var health := player.health
	var grabbed := false
	for i in 200:
		grabbed = grabbed or player.is_grabbed()
		if grabbed and not player.is_grabbed():
			break
		await _wait_frames(1)
	await _wait_frames(5)
	return [grabbed, player.global_position, health - player.health, jelly]


## By a brink it throws the player over the sky.
func _check_grab_edge() -> void:
	var ground := SkyGround.new([Rect2(-3000, -3000, 3300, 6000)])
	var got: Array = await _grab(ground)
	var at: Vector2 = got[1]
	_check(got[0] and ground.fall_at(at) != NelvarGround.NO_DROP,
		"By the brink: grabbed %s, set down at %s %s" % [got[0], at.round(), "over the sky" if ground.fall_at(at) != 0 else "on the land"])


## Far from a brink it sets the player down on the land, unhurt.
func _check_grab_far() -> void:
	var ground := SkyGround.new([Rect2(-3000, -3000, 6000, 6000)])
	var got: Array = await _grab(ground)
	var at: Vector2 = got[1]
	_check(got[0] and ground.fall_at(at) == NelvarGround.NO_DROP and got[2] == 0.0,
		"Far from a brink: grabbed %s, on the land %s, lost %.0f" % [got[0], ground.fall_at(at) == 0, got[2]])


## A step out of the locked ring, flight and a fresh shove each spare the player.
func _check_grab_dodges() -> void:
	var spared: Array[bool] = []
	for way in ["step", "fly", "shove"]:
		var made: Array = await _scene(Vector2(200, 0), Vector2.ZERO, null, ["grab"])
		var player: NelvarPlayer = made[0]
		var jelly: NelvarSkyJelly = made[1]
		var hovered := await _until(jelly, State.HOVER, 30)
		for i in 80:
			if jelly.grab_mark().is_locked():
				break
			await _wait_frames(1)
		match way:
			"step":
				player.global_position += Vector2(0, 120)
			"fly":
				player._try_speed_boost()
			"shove":
				player.shove(Vector2.RIGHT * 20.0, 0.05)
		var grabbed := false
		for i in 40:
			grabbed = grabbed or player.is_grabbed()
			await _wait_frames(1)
		spared.append(hovered and not grabbed)
	_check(not spared.has(false), "Spared by a step, flight, a shove: %s" % [spared])


## Compression: flying it slips out; deflated it is held.
func _check_hold() -> void:
	var made: Array = await _scene(Vector2(0, 250), Vector2.ZERO, null, ["lash", "rain"])
	var jelly: NelvarSkyJelly = made[1]
	jelly.apply_hold(3.0)
	var slipped := not jelly.can_be_held() and not jelly.is_held()
	jelly._start_sink()
	jelly.apply_hold(3.0)
	_check(slipped and jelly.is_held(),
		"Flying it slipped out %s; deflated held %s" % [slipped, jelly.is_held()])


## A push in the lift breaks it off.
func _check_push() -> void:
	var made: Array = await _scene(Vector2(0, 250), Vector2.ZERO, null, ["lash"])
	var jelly: NelvarSkyJelly = made[1]
	var lifted := await _until(jelly, State.LIFT, 30)
	jelly.apply_knockback(Vector2.RIGHT * 400.0)
	_check(lifted and jelly.state() == State.FIGHT and not jelly.lash_mark().is_shown(),
		"A push in the lift: lifted %s, now %s, the strip shown %s" % [lifted, State.keys()[jelly.state()], jelly.lash_mark().is_shown()])


## Pushed over the sky, it flies back to the land, not attacking on the way.
func _check_sky() -> void:
	var ground := SkyGround.new([Rect2(-3000, -3000, 3300, 6000)])
	var made: Array = await _scene(Vector2(-100, 0), Vector2(200, 0), ground, ["lash", "rain"])
	var jelly: NelvarSkyJelly = made[1]
	jelly._lash_cooldown_left = 1000.0
	jelly._rain_cooldown_left = 1000.0
	jelly.apply_knockback(Vector2.RIGHT * 1000.0)
	jelly._lash_cooldown_left = 0.0
	jelly._rain_cooldown_left = 0.0
	var returned := false
	var attacked_over_sky := false
	var was_over := false
	var back := false
	for i in 600:
		var over := ground.fall_at(jelly.global_position) != NelvarGround.NO_DROP
		was_over = was_over or over
		returned = returned or jelly.state() == State.RETURN
		attacked_over_sky = attacked_over_sky or (over and jelly.state() in [State.LIFT, State.SQUEEZE, State.HOVER])
		if was_over and not over and returned:
			back = true
			break
		await _wait_frames(1)
	_check(was_over and returned and back and not attacked_over_sky and jelly.height() >= jelly.low_height,
		"Over the sky: pushed over %s, returned %s, back %s, attacked there %s" % [was_over, returned, back, attacked_over_sky])


## Under half its health: the crack, three tentacles; a tentacle dies in a fall.
func _check_phase() -> void:
	var made: Array = await _scene(Vector2(0, 250), Vector2.ZERO)
	var jelly: NelvarSkyJelly = made[1]
	var phases: Array[int] = []
	jelly.phase_changed.connect(func(p: int) -> void: phases.append(p))
	jelly._enter(State.LOW, 100.0)
	jelly.take_damage(jelly.max_health * 0.55)
	var cracked := jelly.state() == State.CRACK
	await _wait_frames(2)
	var torn := jelly.torn_tentacles().filter(func(t: NelvarJellyTentacle) -> bool:
		return is_instance_valid(t) and not t.is_dead())
	var fell := false
	if not torn.is_empty():
		var tentacle: NelvarJellyTentacle = torn[0]
		tentacle.fall()
		fell = tentacle.is_dead()
	_check(phases == [1] and cracked and torn.size() == 3 and fell,
		"Phase 2: phases %s, cracked %s, %d tentacles, one died in a fall %s" % [phases, cracked, torn.size(), fell])


## The player on another island for leave_time: it flies to them.
func _check_dead_end() -> void:
	var ground := SkyGround.new([Rect2(-1000, -1000, 2000, 2000), Rect2(1400, -1000, 1600, 2000)])
	var made: Array = await _scene(Vector2(1900, 0), Vector2(600, 0), ground)
	var jelly: NelvarSkyJelly = made[1]
	await _wait_frames(int(jelly.leave_time * 60.0) + 600)
	_check(ground.island_at(jelly.global_position) == 1,
		"The player on the other island: the jelly at %s (island %d), not on theirs" % [
		jelly.global_position.round(), ground.island_at(jelly.global_position)])
