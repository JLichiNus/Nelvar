extends "res://tests/support/enemy_test.gd"
## The Frozen Beast, the ice cave's mini-boss, in a bare world (a stand-in ground gives it
## stone, ice, a thin patch, a crevasse, water): its art; touching it is safe; its health;
## asleep in its wall (the first hit doubled, it wakes, the cone of the burst hurts in it and
## not beside it); the shell; the run (the skid's tail on ice at least 4× that on stone, the
## player on the strip hurt and not shoved, a sidestep spares them; into a wall: stunned, a
## slab off, ×1.5; over a crevasse: −10%, it climbs and then brakes before the brink); thin
## ice breaks under it, it swims out; the swipe; a push carries it farther on ice and breaks
## its brace; compression mid-run on ice leaves it spinning; phase 2 (the shed, two sectors);
## the dig (a shot does nothing to the bump, a wave tears it out; the ring of its exit); the
## dead end (it digs to the player).
## Run: godot --headless --path . --script tests/test_frozen_beast.gd

const BEAST_SCENE := preload("res://enemies/frozen_beast/frozen_beast.tscn")
const State := NelvarFrozenBeast.State
var _ticks := float(Engine.physics_ticks_per_second)
var _sleeper_player: NelvarPlayer


## Stone left of ice_x, ice right of it; a thin patch, a crevasse and water where set.
class IceGround extends NelvarGround:
	var ice_x := 100000.0
	var thin := Rect2()
	var crevasse := Rect2()
	var water := Rect2()

	func ice_at(point: Vector2) -> int:
		if water.has_point(point):
			return NelvarIceData.Surface.WATER
		if thin.has_point(point):
			return NelvarIceData.Surface.THIN
		return NelvarIceData.Surface.ICE if point.x >= ice_x else NelvarIceData.Surface.STONE

	func grip_at(point: Vector2) -> float:
		return 1.0 if ice_at(point) == NelvarIceData.Surface.STONE else NelvarIceData.ICE_GRIP

	func fall_at(point: Vector2) -> int:
		if crevasse.has_point(point):
			return NelvarIceData.Fall.CREVASSE
		if water.has_point(point):
			return NelvarIceData.Fall.WATER
		return NO_DROP

	func is_safe_landing(point: Vector2) -> bool:
		return fall_at(point) == NO_DROP

	func can_spawn_at(point: Vector2, _radius: float) -> bool:
		return fall_at(point) == NO_DROP


## The map's ice breaker: counts the holes asked for.
class Hazards extends RefCounted:
	var breaks := 0

	func break_at(_point: Vector2, _radius: float) -> void:
		breaks += 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_art()
	_check_health()
	await _check_touch()
	await _check_sleeper()
	await _check_cone(true)
	await _check_cone(false)
	await _check_shell()
	await _check_tails()
	await _check_ram(false)
	await _check_ram(true)
	await _check_wall()
	await _check_crevasse()
	await _check_thin()
	await _check_swipe(false)
	await _check_swipe(true)
	await _check_push()
	await _check_brace_push()
	await _check_spin()
	await _check_phase()
	await _check_dig()
	await _check_ring(true)
	await _check_ring(false)
	await _check_dead_end()
	if is_instance_valid(_world):
		_world.free()
	NelvarFrozenBeastArt.stop_warming()
	_finish("%d frozen beast checks; art, touch, health, sleeper, cone, shell, tails, run, wall, crevasse, thin ice, swipe, push, spin, phase, dig, ring, dead end." % _checks)


## A beast at `at` looking along `angle`, in its fight with every attack waiting.
func _add_beast(at: Vector2, angle: float, ground: NelvarGround = null) -> NelvarFrozenBeast:
	var beast := BEAST_SCENE.instantiate() as NelvarFrozenBeast
	beast.position = at
	beast.location_number = 1
	beast.ground = ground
	beast.hazards = Hazards.new()
	beast._ram_cooldown_left = 100.0
	beast._swipe_cooldown_left = 100.0
	beast._dig_cooldown_left = 100.0
	_world.add_child(beast)
	beast._facing = angle
	beast.begin_fight()
	beast._enter(State.FIGHT)
	beast._gap_left = 0.0
	return beast


## A world with the player at `player_at` (none if INF) and a beast at the middle.
func _scene(player_at: Vector2, ground: NelvarGround = null) -> Array:
	_fresh_world()
	var player := _add_player(player_at) if player_at.is_finite() else null
	var beast := _add_beast(Vector2.ZERO, 0.0, ground)
	await _wait_frames(2)
	return [player, beast]


func _until(beast: NelvarFrozenBeast, state: State, frames: int) -> bool:
	for i in frames:
		if not is_instance_valid(beast) or beast.state() == state:
			break
		await _wait_frames(1)
	return is_instance_valid(beast) and beast.state() == state


func _add_wall(at: Vector2, size: Vector2) -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = NelvarObstacle.WORLD_LAYER
	wall.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	wall.add_child(shape)
	wall.position = at
	_world.add_child(wall)


func _check_art() -> void:
	_fresh_world()
	var beast := BEAST_SCENE.instantiate() as NelvarFrozenBeast
	_world.add_child(beast)
	NelvarFrozenBeastArt.stop_warming()
	var look := NelvarFrozenBeastArt.look_of(beast)
	var started := Time.get_ticks_msec()
	var seen := {}
	var empty := 0
	var poses := [NelvarFrozenBeast.Pose.FROZEN, NelvarFrozenBeast.Pose.STAND, NelvarFrozenBeast.Pose.BRACE_0,
		NelvarFrozenBeast.Pose.REAR, NelvarFrozenBeast.Pose.SWIM_0, NelvarFrozenBeast.Pose.DEATH_2]
	for pose: int in poses:
		for painted in [0, 4, 8]:
			var images: Array = NelvarFrozenBeastArt.paint(look, pose, painted)
			var image: Image = images[0]
			if image == null or image.is_invisible():
				empty += 1
			else:
				seen[image.get_data()] = true
	var count := poses.size() * 3
	var each := (Time.get_ticks_msec() - started) / float(count)
	print("Frozen beast art: %.0f ms an image, the whole set ~%.1f s" % [each,
		each * NelvarFrozenBeast.Pose.size() * NelvarFrozenBeastArt.PAINTED / 1000.0])
	_check(empty == 0 and seen.size() == count, "Art: %d empty, %d unique of %d" % [empty, seen.size(), count])


func _check_health() -> void:
	_fresh_world()
	var beast := BEAST_SCENE.instantiate() as NelvarFrozenBeast
	beast.location_number = 1
	_world.add_child(beast)
	_check(is_equal_approx(beast.max_health, 8000.0), "Health on the first map: %.0f, not 8000" % beast.max_health)


func _check_touch() -> void:
	var made: Array = await _scene(Vector2(-80, 0))
	var player: NelvarPlayer = made[0]
	var health := player.health
	await _wait_frames(60)
	_check(player.health == health, "Touching it the player lost %.0f" % (health - player.health))


## A beast asleep in a wall above the middle, its face down (the player at `player_at`).
func _add_sleeper(player_at: Vector2) -> NelvarFrozenBeast:
	_fresh_world()
	_sleeper_player = _add_player(player_at)
	var beast := BEAST_SCENE.instantiate() as NelvarFrozenBeast
	beast.location_number = 1
	beast.lair_wall = Vector2(0, -200)
	beast.lair_rest = Vector2.ZERO
	beast.lair_face = Vector2.DOWN
	beast.position = beast.lair_wall
	beast._ram_cooldown_left = 100.0
	beast._swipe_cooldown_left = 100.0
	_world.add_child(beast)
	await _wait_frames(2)
	return beast


## The first hit on it asleep is doubled and wakes it; the next is not.
func _check_sleeper() -> void:
	var beast := await _add_sleeper(Vector2(3000, 0))
	var asleep := beast.state() == State.FROZEN
	var before := beast.health
	beast.take_damage(100.0)
	var first := before - beast.health
	var woke := beast.state() == State.WAKE
	before = beast.health
	beast.take_damage(100.0)
	var second := before - beast.health
	_check(asleep and woke and second > 0.0 and is_equal_approx(first, second * 2.0),
		"Sleeper: asleep %s, woke %s, the first hit took %.0f, the second %.0f" % [asleep, woke, first, second])


## The player comes to its wall `inside` the cone of the burst or beside it.
func _check_cone(inside: bool) -> void:
	var beast := await _add_sleeper(Vector2(0, 80) if inside else Vector2(300, -74))
	var player := _sleeper_player
	var health := player.health
	var woke := await _until(beast, State.WAKE, 30)
	await _until(beast, State.FIGHT, int(_ticks * 3.0))
	await _wait_frames(int(_ticks))
	var lost := health - player.health
	_check(woke and beast.state() == State.FIGHT and is_equal_approx(lost, beast.burst_damage if inside else 0.0),
		"Burst with the player %s the cone: woke %s, state %d, they lost %.0f" % [
		"in" if inside else "beside", woke, beast.state(), lost])


## With all three slabs a shot passes at 55%.
func _check_shell() -> void:
	var made: Array = await _scene(Vector2(-3000, 0))
	var beast: NelvarFrozenBeast = made[1]
	var before := beast.health
	beast.take_damage(100.0, Vector2(100, 0))
	_check(beast.slabs() == 3 and is_equal_approx(before - beast.health, 55.0),
		"Shell: %d slabs, a shot of 100 took %.0f" % [beast.slabs(), before - beast.health])


## The skid's tail on ice is at least 4× that on stone.
func _check_tails() -> void:
	var ground := IceGround.new()
	ground.ice_x = 0.0
	var made: Array = await _scene(Vector2.INF, ground)
	var beast: NelvarFrozenBeast = made[1]
	var stone: Dictionary = beast.slide_path(Vector2(-1500, 0), Vector2.LEFT, 300.0, beast.ram_speed)
	var ice: Dictionary = beast.slide_path(Vector2(500, 0), Vector2.RIGHT, 300.0, beast.ram_speed)
	_check(stone.tail > 0.0 and ice.tail >= stone.tail * 4.0,
		"Tails: %.0f on stone, %.0f on ice" % [stone.tail, ice.tail])


## The player 400 ahead on stone: the run hurts them once and does not shove them.
## `step_off`: they step aside once the strip locks.
func _check_ram(step_off: bool) -> void:
	var made: Array = await _scene(Vector2(400, 0), IceGround.new())
	var player: NelvarPlayer = made[0]
	var beast: NelvarFrozenBeast = made[1]
	beast._ram_cooldown_left = 0.0
	var context := "Run (stepped off): " if step_off else "Run: "
	if not await _until(beast, State.BRACE, 60):
		_check(false, context + "it never braced (state %d)" % beast.state())
		return
	var health := player.health
	var moved := false
	var from := player.global_position
	for i in 200:
		await _wait_frames(1)
		if step_off and not moved and beast._ram_locked:
			moved = true
			player.global_position = Vector2(400, 220)
			from = player.global_position
		if beast.state() == State.HALT:
			break
	var shoved := player.global_position.distance_to(from)
	var lost := health - player.health
	_check(beast.state() == State.HALT and is_equal_approx(lost, 0.0 if step_off else beast.ram_damage) and shoved < 5.0,
		context + "state %d, the player lost %.0f, shoved %.0f" % [beast.state(), lost, shoved])


## A run into a wall: stunned, a slab off, hits pass ×1.5.
func _check_wall() -> void:
	var made: Array = await _scene(Vector2(-3000, 0), IceGround.new())
	var beast: NelvarFrozenBeast = made[1]
	_add_wall(Vector2(330, 0), Vector2(40, 600))
	await _wait_frames(1)
	beast._start_brace()
	beast._ram_locked = true
	beast._ram_strip = 600.0
	beast._ram_path = beast.slide_path(Vector2.ZERO, Vector2.RIGHT, 600.0, beast.ram_speed)
	beast._ram_dir = Vector2.RIGHT
	beast._facing = 0.0
	beast._ram()
	var stunned := await _until(beast, State.STUN, 90)
	var before := beast.health
	beast.take_damage(100.0, Vector2(100, 0))
	var expected := 100.0 * beast.shell_scale[2] * beast.stun_scale
	_check(stunned and beast.slabs() == 2 and is_equal_approx(before - beast.health, expected),
		"Wall: stunned %s, %d slabs, a shot of 100 took %.0f (%.0f)" % [stunned, beast.slabs(), before - beast.health, expected])


## A run over a crevasse: −10% past the shell, it climbs out, then its next run stops short
## of the brink.
func _check_crevasse() -> void:
	var ground := IceGround.new()
	ground.crevasse = Rect2(250, -400, 60, 800)
	var made: Array = await _scene(Vector2(500, 0), ground)
	var player: NelvarPlayer = made[0]
	var beast: NelvarFrozenBeast = made[1]
	player.global_position = Vector2(500, 0)
	beast.climb_time = 0.5
	beast._ram_cooldown_left = 0.0
	var before := beast.health
	var climbed := await _until(beast, State.CLIMB, 200)
	var lost := before - beast.health
	await _until(beast, State.FIGHT, 60)
	var x := beast.global_position.x
	var way := Vector2.RIGHT if x < 280.0 else Vector2.LEFT
	var path: Dictionary = beast.slide_path(beast.global_position, way, 600.0, beast.ram_speed)
	var reach: float = path.strip + path.tail
	var brink := 250.0 - x if way == Vector2.RIGHT else x - 310.0
	_check(climbed and is_equal_approx(lost, beast.max_health * beast.fall_share) and beast.slabs() == 2
		and path.end != NelvarSlideMark.End.EDGE and reach < brink,
		"Crevasse: climbed %s, lost %.0f, %d slabs; the next run goes %.0f of %.0f to the brink, end %d" % [
		climbed, lost, beast.slabs(), reach, brink, path.end])


## On thin ice it breaks through and swims to firm floor.
func _check_thin() -> void:
	var ground := IceGround.new()
	ground.thin = Rect2(-100, -100, 200, 200)
	var made: Array = await _scene(Vector2.INF, ground)
	var beast: NelvarFrozenBeast = made[1]
	var hazards := beast.hazards as Hazards
	var swam := await _until(beast, State.SWIM, 30)
	var out := await _until(beast, State.FIGHT, int(_ticks * 5.0))
	_check(hazards.breaks == 1 and swam and out and ground.ice_at(beast.global_position) == NelvarIceData.Surface.STONE,
		"Thin ice: %d breaks, swam %s, out %s at %s" % [hazards.breaks, swam, out, beast.global_position.round()])


## The player 100 ahead: the swipe hurts them; `step_off`: they leave once its sector locks.
func _check_swipe(step_off: bool) -> void:
	var made: Array = await _scene(Vector2(100, 0))
	var player: NelvarPlayer = made[0]
	var beast: NelvarFrozenBeast = made[1]
	beast._swipe_cooldown_left = 0.0
	var context := "Swipe (stepped off): " if step_off else "Swipe: "
	if not await _until(beast, State.REAR, 30):
		_check(false, context + "it never reared (state %d)" % beast.state())
		return
	var health := player.health
	var moved := false
	for i in 90:
		await _wait_frames(1)
		if step_off and not moved and not beast._arcs.is_empty() and beast._arcs[0].z > 0.5:
			moved = true
			player.global_position = Vector2(-60, 220)
		if beast.state() == State.LOWER:
			break
	var lost := health - player.health
	_check(beast.state() == State.LOWER and is_equal_approx(lost, 0.0 if step_off else beast.swipe_damage),
		context + "state %d, the player lost %.0f" % [beast.state(), lost])


## How far one push carries it from the middle of `ground`.
func _pushed(ground: IceGround) -> float:
	var made: Array = await _scene(Vector2.INF, ground)
	var beast: NelvarFrozenBeast = made[1]
	beast.apply_knockback(Vector2(1000, 0))
	await _wait_frames(int(_ticks * 1.5))
	return beast.global_position.x


## The same push carries it farther on ice than on stone.
func _check_push() -> void:
	var stone := await _pushed(IceGround.new())
	var ice_ground := IceGround.new()
	ice_ground.ice_x = -100000.0
	var ice := await _pushed(ice_ground)
	_check(ice > stone * 4.0 and ice > 80.0, "Push: %.0f on stone, %.0f on ice" % [stone, ice])


## A push breaks off its brace.
func _check_brace_push() -> void:
	var made: Array = await _scene(Vector2(400, 0), IceGround.new())
	var beast: NelvarFrozenBeast = made[1]
	beast._start_brace()
	await _wait_frames(5)
	beast.apply_knockback(Vector2(-600, 0))
	await _wait_frames(int(_ticks * 1.2))
	_check(beast.state() != State.RAM and beast.state() != State.SKID and beast.state() != State.BRACE
		and beast._ram_cooldown_left > 0.0, "Brace pushed: state %d" % beast.state())


## Compression mid-run on ice: let go, it spins.
func _check_spin() -> void:
	var ground := IceGround.new()
	ground.ice_x = -100000.0
	var made: Array = await _scene(Vector2.INF, ground)
	var beast: NelvarFrozenBeast = made[1]
	beast._start_brace()
	var ran := await _until(beast, State.RAM, int(_ticks * 1.5))
	beast.apply_hold(0.5)
	var spun := await _until(beast, State.SPIN, int(_ticks * 1.5))
	_check(ran and spun, "Compression in the run on ice: ran %s, spun %s (state %d)" % [ran, spun, beast.state()])


## Half its health: phase 2, the shed takes every slab, the swipe has two sectors.
func _check_phase() -> void:
	var made: Array = await _scene(Vector2.INF)
	var beast: NelvarFrozenBeast = made[1]
	var phases: Array[int] = []
	beast.phase_changed.connect(func(phase: int) -> void: phases.append(phase))
	beast.take_damage((beast.max_health * 0.5 + 10.0) / beast.shell_scale[3])
	var shedding := beast.state() == State.SHED
	await _until(beast, State.FIGHT, int(_ticks * 3.0))
	beast._start_rear()
	_check(phases == [1] and shedding and beast.slabs() == 0 and beast._arcs.size() == 2,
		"Phase 2: phases %s, shedding %s, %d slabs, %d sectors" % [phases, shedding, beast.slabs(), beast._arcs.size()])


## Under the floor: a shot does nothing to the bump, a wave (its hit and push) tears it out.
func _check_dig() -> void:
	var made: Array = await _scene(Vector2(-3000, 0))
	var beast: NelvarFrozenBeast = made[1]
	beast._start_dig(false)
	var tunnelled := await _until(beast, State.TUNNEL, int(_ticks * 1.5))
	var before := beast.health
	beast.take_damage(100.0, beast.global_position + Vector2(80, 0))
	var unhurt := beast.health == before and beast.state() == State.TUNNEL
	beast.take_damage(100.0, beast.global_position + Vector2(80, 0))
	beast.apply_knockback(Vector2(-600, 0))
	_check(tunnelled and unhurt and beast.state() == State.STUN,
		"Dig: tunnelled %s, a shot did nothing %s, after a wave state %d" % [tunnelled, unhurt, beast.state()])


## Phase 2 the beast digs to the player: its exit's ring hurts them; `inside` false: they
## leave once it rings.
func _check_ring(inside: bool) -> void:
	var made: Array = await _scene(Vector2(350, 0))
	var player: NelvarPlayer = made[0]
	var beast: NelvarFrozenBeast = made[1]
	beast.phase = 1
	beast._slabs = [false, false, false]
	beast._start_dig(false)
	var context := "Ring: " if inside else "Ring (stepped off): "
	if not await _until(beast, State.SURFACE, int(_ticks * 5.0)):
		_check(false, context + "it never surfaced (state %d)" % beast.state())
		return
	if not inside:
		player.global_position = beast.global_position + Vector2(0, 480)
	var health := player.health
	await _until(beast, State.HALF, int(_ticks * 1.5))
	await _wait_frames(int(_ticks))
	var lost := health - player.health
	_check(beast.state() != State.SURFACE and is_equal_approx(lost, beast.emerge_damage if inside else 0.0),
		context + "state %d, the player lost %.0f" % [beast.state(), lost])


## The player behind a wall: it cannot get to them, digs and comes up near them; in phase 1
## it does not hurt them.
func _check_dead_end() -> void:
	var made: Array = await _scene(Vector2(1000, 0))
	var player: NelvarPlayer = made[0]
	var beast: NelvarFrozenBeast = made[1]
	_add_wall(Vector2(300, 0), Vector2(40, 3000))
	beast.unreachable_time = 1.0
	var health := player.health
	var came := false
	for i in int(_ticks * 10.0):
		await _wait_frames(1)
		if beast.state() == State.HALF:
			came = true
			break
	var distance := beast.global_position.distance_to(player.global_position)
	_check(came and distance < 400.0 and player.health == health,
		"Dead end: came up %s, %.0f from the player, they lost %.0f" % [came, distance, health - player.health])
