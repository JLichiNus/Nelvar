extends "res://tests/support/enemy_test.gd"
## The Hopper: it idles, winds up and jumps a random way along an arc over its shrinking
## shadow, airborne (off the hazards' list) the whole way; it asks the ground about the
## landing and the middle of a jump and stays put unless both are safe; it slides on
## after a landing on ice, bounces off walls and brinks, hurts a player it touches,
## takes the wave's hit and push, lands at once and freezes under compression, grows in
## when spawned, and dies (counted, its collider off, frozen mid-jump, freed).
## The elemental hoppers: a landing jump comes no oftener than the cooldown, its mark is
## down from the windup, follows a push and goes under compression; resin slows till it
## dries, a gust bends shots, is blown onto enemies and hurts without pushing, ice shards
## fly out along the mark's rays and hurt once, not in the air; the maps bring only their own element's hopper.
## Run: godot --headless --path . --script tests/test_hopper.gd

const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const EARTH_SCENE := preload("res://enemies/hopper/earth/hopper_earth.tscn")
const ICE_SCENE := preload("res://enemies/hopper/ice/hopper_ice.tscn")
const GUST_SCENE := preload("res://enemies/hopper/air/hopper_gust.tscn")
const WAVE_SCENE := preload("res://attacks/wind_wave/wind_wave.tscn")
const SHOT_SCENE := preload("res://attacks/wind_projectile/wind_projectile.tscn")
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
	await _check_landing_cooldown()
	await _check_mark()
	await _check_resin()
	await _check_gust()
	await _check_spikes()
	_check_maps()
	await _check_double_jump()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d hopper checks; art, jumps, unsafe ground, ice, walls, contact, wave, hold, spawn, death; landings: cooldown, mark, resin, gust, spikes, maps; double jump." % _checks)


func _add_hopper(at: Vector2, idle: float = IDLE, ground: NelvarGround = null,
		scene: PackedScene = HOPPER_SCENE, cooldown: float = -1.0) -> NelvarHopper:
	var hopper := scene.instantiate() as NelvarHopper
	if hopper.landing != null:
		# The scene's landing is shared by every hopper of it: this one gets its own.
		hopper.landing = hopper.landing.duplicate()
		if cooldown >= 0.0:
			hopper.landing.cooldown_min = cooldown
			hopper.landing.cooldown_max = cooldown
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


# --- Elemental hoppers ------------------------------------------------------------

func _effects(group: StringName) -> Array[Node]:
	return get_nodes_in_group(group)


## Landing jumps come no oftener than the cooldown (start to start: the cooldown plus the
## windup and the jump); plain jumps between them put no mark down.
func _check_landing_cooldown() -> void:
	_fresh_world()
	_add_player(Vector2(250, 0))
	var hopper := _add_hopper(Vector2.ZERO, IDLE, null, EARTH_SCENE, 1.0)
	var starts: Array[int] = []
	var marked_at_windup := 0
	var plain_frames := 0
	var plain_marked := 0
	var was := false
	for frame in 360:
		await physics_frame
		var now := hopper._landing_jump
		if now and not was:
			starts.append(frame)
			if not _jumping(hopper) and is_instance_valid(hopper._mark):
				marked_at_windup += 1
		if _jumping(hopper) and not now:
			plain_frames += 1
			if is_instance_valid(hopper._mark):
				plain_marked += 1
		was = now
	var gap := 1000
	for i in range(1, starts.size()):
		gap = mini(gap, starts[i] - starts[i - 1])
	var least := roundi((1.0 + hopper.effect_windup + hopper.jump_duration) * 60.0) - 2
	_check(starts.size() >= 2 and gap >= least,
		"%d landing jumps in 6 s, closest %d frames apart (cooldown 1 s: at least %d)" % [starts.size(), gap, least])
	_check(marked_at_windup == starts.size() and starts.size() > 0, "A landing jump had no mark from its windup")
	_check(plain_frames > 0 and plain_marked == 0, "Plain jumps: %d frames, %d with a mark" % [plain_frames, plain_marked])
	_check(_effects(&"hopper_resin").size() >= 1, "Landing jumps left no resin")


## The mark moves when the hopper is pushed mid-jump and the resin lands under its last
## place; compression in the windup takes the mark away and nothing comes.
func _check_mark() -> void:
	_fresh_world()
	_add_player(Vector2(250, 0))
	var hopper := _add_hopper(Vector2.ZERO, IDLE, null, EARTH_SCENE, 0.0)
	for _i in 120:
		if hopper._landing_jump and _jumping(hopper):
			break
		await physics_frame
	var mark := hopper._mark
	_check(is_instance_valid(mark), "No mark over a landing jump")
	if not is_instance_valid(mark):
		return
	var before := mark.global_position
	hopper.apply_knockback(Vector2.RIGHT * 600.0)
	await physics_frame
	_check(mark.global_position.x - before.x > 40.0, "The mark stayed after a push (%.1f px)" % (mark.global_position.x - before.x))
	var last := mark.global_position
	while hopper._landing_jump:
		last = mark.global_position if is_instance_valid(mark) else last
		await physics_frame
	var puddles := _effects(&"hopper_resin")
	_check(puddles.size() == 1 and (puddles[0] as Node2D).global_position.distance_to(last) < 12.0,
		"The resin is not where the mark was (%d puddles)" % puddles.size())

	_fresh_world()
	_add_player(Vector2(250, 0))
	hopper = _add_hopper(Vector2.ZERO, IDLE, null, EARTH_SCENE, 0.0)
	for _i in 120:
		if hopper._landing_jump:
			break
		await physics_frame
	mark = hopper._mark
	hopper.apply_hold(0.5)
	_check(is_instance_valid(mark) and not hopper._landing_jump, "Compression kept the landing jump")
	await _wait_frames(40)
	_check(not is_instance_valid(mark) and _effects(&"hopper_resin").is_empty(),
		"A held hopper's mark stayed, or its resin came")


## A player on foot in fresh resin is slowed to its share; dried resin slows no more.
func _check_resin() -> void:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	var hopper := _add_hopper(Vector2(400, 400), NEVER, null, EARTH_SCENE)
	await _wait_frames(2)
	var landing := hopper.landing as NelvarResinLanding
	landing.land(hopper, Vector2(10, 0))
	await _wait_frames(3)
	_check(is_equal_approx(player.move_scale, landing.slow), "Resin slowed the player to %s" % player.move_scale)
	var puddle := _effects(&"hopper_resin")[0] as NelvarResinPuddle
	puddle._age = landing.life + 0.01
	await _wait_frames(3)
	_check(is_equal_approx(player.move_scale, 1.0), "Drying resin still slows (%s)" % player.move_scale)
	await _wait_frames(roundi(landing.dry_time * 60.0) + 5)
	_check(not is_instance_valid(puddle), "Dried resin was not freed")


func _add_gust(at: Vector2) -> NelvarHopperGust:
	var gust := GUST_SCENE.instantiate() as NelvarHopperGust
	gust.speed = 0.0
	gust.life = 30.0
	gust.position = at
	_world.add_child(gust)
	return gust


## A shot flies through a gust and turns 25..40°; the wave blows the gust along; a gust
## blown fast hurts an enemy and throws it on; a gust hurts the player and does not push.
func _check_gust() -> void:
	_fresh_world()
	var gust := _add_gust(Vector2.ZERO)
	await _wait_frames(2)
	var shot := SHOT_SCENE.instantiate() as NelvarWindProjectile
	_world.add_child(shot)
	shot.launch(Vector2(-120, 0), Vector2.RIGHT)
	await _wait_frames(20)
	var turned := rad_to_deg(absf(shot.direction.angle())) if is_instance_valid(shot) else 0.0
	_check(is_instance_valid(shot) and turned > gust.bend_min_degrees - 0.5 and turned < gust.bend_max_degrees + 0.5,
		"A shot through a gust: alive %s, turned %.1f°" % [is_instance_valid(shot), turned])

	var wave := WAVE_SCENE.instantiate() as NelvarWindWave
	_world.add_child(wave)
	wave.launch(Vector2(-60, 0), Vector2.RIGHT)
	await _wait_frames(30)
	_check(gust.global_position.x > 100.0, "The wave blew the gust only to %s" % gust.global_position)

	_fresh_world()
	gust = _add_gust(Vector2.ZERO)
	var hopper := _add_hopper(Vector2(150, 0), NEVER)
	await _wait_frames(2)
	gust.apply_knockback(Vector2.RIGHT * 550.0)
	await _wait_frames(30)
	_check(is_equal_approx(hopper.health, hopper.max_health - gust.enemy_damage) and hopper.global_position.x > 170.0,
		"A blown gust: the hopper lost %s and is at %s" % [hopper.max_health - hopper.health, hopper.global_position])

	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	await _wait_frames(2)
	var health := player.health
	gust = _add_gust(Vector2.ZERO)
	await _wait_frames(6)
	_check(is_equal_approx(health - player.health, gust.player_damage), "A gust took %s from the player" % (health - player.health))
	_check(player.global_position.length() < 1.0, "A gust pushed the player to %s" % player.global_position)


## A shard hurts a player on foot on its ray once, not one between the rays or out of
## reach, not one in the air; the volley is gone when the shards are.
func _check_spikes() -> void:
	var ray := Vector2.from_angle(NelvarIceSpikes.RAY_TURN)
	var between := ray.rotated(PI / 8.0)
	var cases := [[ray * 120.0, false, true], [between * 200.0, false, false],
		[ray * 400.0, false, false], [ray * 120.0, true, false]]
	for case: Array in cases:
		_fresh_world()
		var player := _add_player(case[0])
		var hopper := _add_hopper(Vector2(-400, 400), NEVER, null, ICE_SCENE)
		await _wait_frames(2)
		if case[1]:
			player.launch(Vector2.ZERO, 30.0, 1.5)
		var health := player.health
		var landing := hopper.landing as NelvarSpikesLanding
		landing.land(hopper, Vector2.ZERO)
		await _wait_frames(roundi(landing.spike_reach / landing.spike_speed * 60.0) + 20)
		var lost := health - player.health
		var want: float = landing.damage if case[2] else 0.0
		_check(is_equal_approx(lost, want), "Shards, player at %s (in the air: %s) took %s, not %s" % [case[0], case[1], lost, want])
		_check(_effects(&"hopper_spikes").is_empty(), "The shards did not go")


## Every map brings its own element's hopper; the red one is left to the console.
func _check_maps() -> void:
	var maps := {
		"res://locations/earth/thicket/thicket.tscn": "earth",
		"res://locations/air/islands/islands.tscn": "air",
		"res://locations/fire/crater/crater.tscn": "fire",
		"res://locations/ice/cave/cave.tscn": "ice",
		"res://tests/test_arena.tscn": "earth",
	}
	for path: String in maps:
		var text := FileAccess.get_file_as_string(path)
		var own := "res://enemies/hopper/%s/hopper_%s.tscn" % [maps[path], maps[path]]
		_check(text.contains(own) and not text.contains("res://enemies/hopper/hopper.tscn"),
			"%s does not bring the %s hopper only" % [path.get_file(), maps[path]])


## On a late map a landing is followed by a second jump half as long, with its mark down
## from the first landing; on an early map it is not.
func _check_double_jump() -> void:
	_fresh_world()
	var late := _add_hopper(Vector2.ZERO, NEVER)
	late.location_number = 3
	late.double_jump_chance = 1.0
	var early := _add_hopper(Vector2(600.0, 0.0), NEVER)
	early.double_jump_chance = 1.0
	for hopper: NelvarHopper in [late, early]:
		hopper._idle_time_left = 0.05
	await _wait_takeoff(late)
	while _jumping(late):
		await physics_frame
	var marked := is_instance_valid(late._mark)
	var second := await _wait_takeoff(late, 30)
	var length := late._jump_velocity.length() * late.jump_duration
	var short := length >= late.jump_distance_min * late.double_jump_reach - 1.0 \
		and length <= late.jump_distance_max * late.double_jump_reach + 1.0
	# Killed in the air of the second jump, it takes the mark with it.
	var mark := late._mark
	var in_air := _jumping(late) and late._second_jump
	late.take_damage(late.max_health * 100.0)
	var early_again := false
	for _i in 30:
		await physics_frame
		early_again = early_again or (early._second_jump and _jumping(early))
	_check(second and marked and short and not early_again,
		"Double jump: late second %s (marked %s, %.0f long), early second %s" % [
			second, marked, length, early_again])
	_check(in_air and marked and not is_instance_valid(mark),
		"Double jump: killed in the air (%s), its mark stayed" % in_air)
