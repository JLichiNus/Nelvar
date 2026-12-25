extends "res://tests/support/enemy_test.gd"
## The Sculptor's attacks and Разлом (GDD §2.4) in a bare world with Hoppers: the hammer
## winds up slowed, then hits the sector ahead (not behind, not past its reach); it
## regenerates. The hammer, the ridge and the Palisade lay cracks (the roots none), which
## fade in time, no more than the limit; a ridge crossing a crack bursts it and the cracks
## crossing that one with spikes along them, a hammer blow runs a wave along a crack, roots
## crossing a crack hold the enemies along it. The
## ridge of spikes hits along its line, once each, and not past its length; the roots hold
## the enemies in the row (no moving, no push), hurt them every tick, and a new row withers
## the old one. The Palisade does nothing with no enemy around, stands still and vulnerable,
## then hits those inside (a mini-boss through its hurtbox, once) and spares those outside.
## Mutations of its kit, the body's animations and the HUD.
## Run: godot --headless --path . --script tests/test_sculptor.gd

const SCULPTOR_SCENE := preload("res://player/sculptor/sculptor.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")
const RHINO_SCENE := preload("res://enemies/rhino_beetle/rhino_beetle.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_hammer()
	await _check_fault()
	await _check_spikes()
	await _check_roots()
	await _check_palisade()
	await _check_palisade_mini_boss()
	_check_mutations()
	await _check_look()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d sculptor checks; hammer: windup, sector, reach, stun; fault: lay, fade, limit, spikes through a network, wave, roots; regen; spikes; roots: hold, push, tick, wither; palisade, a mini-boss under it; mutations; look." % _checks)


func _sculptor() -> NelvarSculptor:
	_fresh_world()
	var sculptor := SCULPTOR_SCENE.instantiate() as NelvarSculptor
	_world.add_child(sculptor)
	# No keys and no mouse: the test aims and acts itself.
	sculptor.set_process(false)
	sculptor.aim_direction = Vector2.RIGHT
	return sculptor


## A Hopper at `at`; `held` keeps it still for the whole case.
func _hopper(at: Vector2, held := true) -> NelvarEnemy:
	var hopper := HOPPER_SCENE.instantiate() as NelvarEnemy
	hopper.position = at
	_world.add_child(hopper)
	if held:
		hopper.apply_hold(60.0)
	return hopper


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


## Dead or already gone (a freed enemy must not be touched: Godot crashes on it).
func _dead(enemy: Variant) -> bool:
	return not is_instance_valid(enemy) or (enemy as NelvarEnemy).is_dead()


func _count(type: Variant) -> int:
	var found := 0
	for node in _world.find_children("*", "", true, false):
		if is_instance_of(node, type):
			found += 1
	return found


func _check_hammer() -> void:
	var sculptor := _sculptor()
	var ahead := _hopper(Vector2(110.0, 0.0))
	var behind := _hopper(Vector2(-110.0, 0.0))
	var far := _hopper(Vector2(200.0, 0.0))
	await _wait(0.05)
	for hopper in [ahead, behind, far]:
		hopper.health = 1000.0
	var expected := sculptor.base_damage() * sculptor.kit.hammer_damage_percent / 100.0
	sculptor.kit.try_hammer()
	await _wait(0.15)
	_check(is_equal_approx(ahead.health, 1000.0), "The hammer hit before its windup ended")
	_check(is_equal_approx(sculptor.ability_speed_scale, sculptor.kit.hammer_slow), "The windup does not slow the Sculptor")
	var body := sculptor.body_visual as NelvarSculptorBody
	_check(body.attack == &"hammer" and String(body.sprite.animation).begins_with("hammer_"),
		"The body plays %s on a hammer blow" % body.sprite.animation)
	sculptor.kit.try_spikes(Vector2(300.0, 0.0))
	_check(sculptor.ability_cooldown_left(&"spikes") == 0.0, "The ridge went up during the hammer's windup")
	await _wait(0.3)
	_check(is_equal_approx(ahead.health, 1000.0 - expected),
		"The hammer did %s, not %s" % [1000.0 - ahead.health, expected])
	_check(is_equal_approx(behind.health, 1000.0), "The hammer hit behind the Sculptor")
	_check(is_equal_approx(far.health, 1000.0), "The hammer reached past its reach")
	_check(is_equal_approx(sculptor.ability_speed_scale, 1.0), "The Sculptor stayed slowed after the blow")
	_check(sculptor.ability_cooldown_left(&"hammer") == 0.0, "The hammer shows a cooldown on the HUD")
	_check(ahead.has_meta(&"hammer_stun_until"), "The hammer did not stun the enemy it hit")
	sculptor.kit.try_hammer()
	await _wait(0.45)
	_check(is_equal_approx(ahead.health, 1000.0 - expected), "The hammer went again during its pause")
	await _wait(1.3)
	_check(_count(NelvarHammerBlow) == 0, "A hammer blow stayed in the world")


func _check_fault() -> void:
	var sculptor := _sculptor()
	var kit := sculptor.kit
	await _wait(0.05)
	# Своя броня, без надбавки стоя.
	var health := sculptor.health
	sculptor.take_damage(10.0)
	_check(is_equal_approx(health - sculptor.health, 10.0 * 0.7),
		"Standing, a hit of 10 took %s, not 7" % (health - sculptor.health))
	health = sculptor.health
	await _wait(1.0)
	_check(sculptor.health > health + 0.4, "The Sculptor does not regenerate")
	# Молот кладёт дугу перед собой.
	kit.try_hammer()
	await _wait(0.45)
	var faults := kit.faults()
	_check(faults.size() == 1 and not faults[0].closed, "The hammer left %d cracks, not one arc" % faults.size())
	if faults.is_empty():
		return
	var arc := faults[0]
	var tip := arc.points[0]
	_check(tip.distance_to(Vector2.ZERO) > kit.hammer_reach * 0.4 and tip.y < -30.0,
		"The hammer's arc does not bend round in front of it (%s)" % tip)
	# Корни трещин не кладут, а пересекая дугу, прорастают вдоль неё.
	var along := _hopper(tip, false)
	await _wait(0.05)
	kit.try_roots(Vector2(400.0, 0.0))
	await _wait(0.4)
	_check(kit.faults().is_empty(), "The roots left a crack or did not burst the one they crossed")
	_check(along.is_rooted(), "The roots did not grow along the crack they crossed")
	_check(kit.root_row().distance_to(tip) < 10.0, "The row does not count the crack it spread along")
	along.queue_free()

	# Сеть: Гряда пересекает дугу, дуга — трещину, уходящую вверх; шипы бегут по обеим.
	sculptor = _sculptor()
	kit = sculptor.kit
	kit.lay_fault(PackedVector2Array([Vector2(100.0, 60.0), Vector2(100.0, -60.0)]), false, Vector2.ZERO)
	kit.lay_fault(PackedVector2Array([Vector2(100.0, -60.0), Vector2(100.0, -300.0)]), false, Vector2.ZERO)
	var far := _hopper(Vector2(110.0, -260.0))
	var beside := _hopper(Vector2(-200.0, -260.0))
	await _wait(0.05)
	far.health = 1000.0
	beside.health = 1000.0
	kit.try_spikes(Vector2(400.0, 0.0))
	await _wait(1.2)
	var spike := sculptor.attack_damage(kit.fault_spike_percent)
	_check(is_equal_approx(far.health, 1000.0 - spike),
		"Spikes along the network did %s far from the ridge, not %s" % [1000.0 - far.health, spike])
	_check(is_equal_approx(beside.health, 1000.0), "The blast hit away from every crack")
	faults = kit.faults()
	_check(faults.size() == 1 and faults[0].points[0].x > 0.0,
		"After the blast %d cracks lie, not the ridge's own" % faults.size())

	# Молот по трещине: волна бежит по ней дальше его размаха.
	sculptor = _sculptor()
	kit = sculptor.kit
	kit.lay_fault(PackedVector2Array([Vector2(60.0, 0.0), Vector2(60.0, -320.0)]), false, Vector2.ZERO)
	var wave_hit := _hopper(Vector2(70.0, -290.0))
	await _wait(0.05)
	wave_hit.health = 1000.0
	kit.try_hammer()
	await _wait(1.0)
	var wave := sculptor.attack_damage(kit.fault_wave_percent)
	_check(is_equal_approx(wave_hit.health, 1000.0 - wave),
		"The wave along the crack did %s, not %s" % [1000.0 - wave_hit.health, wave])

	# Молот не взрывает дугу прошлого удара: обе трещины лежат.
	sculptor = _sculptor()
	kit = sculptor.kit
	kit.try_hammer()
	await _wait(kit.hammer_windup + 0.1)
	sculptor.reset_cooldowns()
	kit.try_hammer()
	await _wait(kit.hammer_windup + 0.1)
	_check(kit.faults().size() == 2, "A hammer blow burst its own last arc (%d cracks lie)" % kit.faults().size())

	# Трещины гаснут, и их не больше предела.
	for i in kit.fault_limit + 3:
		var x := 800.0 + i * 100.0
		kit.lay_fault(PackedVector2Array([Vector2(x, 0.0), Vector2(x, 60.0)]), false, Vector2.ZERO)
	_check(kit.faults().size() == kit.fault_limit, "%d cracks lie, past the limit" % kit.faults().size())
	await _wait(NelvarFault.LIFETIME + 0.3)
	_check(kit.faults().is_empty() and _count(NelvarFault) == 0, "The cracks did not fade")


func _check_spikes() -> void:
	var sculptor := _sculptor()
	var near := _hopper(Vector2(150.0, 0.0))
	var end := _hopper(Vector2(420.0, 8.0))
	var past := _hopper(Vector2(520.0, 0.0))
	var aside := _hopper(Vector2(200.0, 110.0))
	await _wait(0.05)
	for hopper in [near, end, past, aside]:
		hopper.health = 1000.0
	var expected := sculptor.base_damage() * sculptor.kit.spikes_damage_percent / 100.0
	sculptor.kit.try_spikes(Vector2(300.0, 0.0))
	await _wait(0.15)
	_check(is_equal_approx(near.health, 1000.0), "The ridge went up before the Sculptor reached the ground")
	await _wait(0.6)
	_check(is_equal_approx(near.health, 1000.0 - expected), "The ridge did %s, not %s once" % [1000.0 - near.health, expected])
	_check(is_equal_approx(end.health, 1000.0 - expected), "The ridge did not reach the end of its length")
	_check(is_equal_approx(past.health, 1000.0), "The ridge went past its length")
	_check(is_equal_approx(aside.health, 1000.0), "The ridge hit beside its line")
	_check(sculptor.ability_cooldown_left(&"spikes") > 0.0, "The ridge has no cooldown")
	await _wait(1.2)
	_check(_count(NelvarSpikeRidge) == 0, "A ridge stayed in the world")


func _check_roots() -> void:
	var sculptor := _sculptor()
	var caught := _hopper(Vector2(200.0, 10.0), false)
	var free := _hopper(Vector2(200.0, 160.0))
	await _wait(0.05)
	caught.health = 1000.0
	sculptor.kit.try_roots(Vector2(400.0, 0.0))
	await _wait(0.3)
	_check(caught.is_rooted(), "The roots did not take the Hopper in their row")
	_check(not free.is_rooted(), "The roots took a Hopper outside their row")
	var at := caught.global_position
	caught.apply_knockback(Vector2(800.0, 0.0))
	await _wait(2.0)
	_check(caught.global_position.distance_to(at) < 1.0,
		"A rooted Hopper moved %s" % caught.global_position.distance_to(at))
	var tick := sculptor.attack_damage(sculptor.kit.roots_damage_percent)
	var ticks := (1000.0 - caught.health) / tick
	_check(ticks >= 3.0 and ticks <= 5.0 and is_equal_approx(ticks, roundf(ticks)),
		"The roots hurt %s ticks in 2 s" % ticks)
	_check(sculptor.kit.root_row().held_count() == 1, "The row holds %d" % sculptor.kit.root_row().held_count())
	_check(sculptor.ability_cooldown_left(&"roots") > 0.0, "The roots have no cooldown")
	# A new row: the old one withers and lets go.
	var first := sculptor.kit.root_row()
	sculptor.reset_cooldowns()
	sculptor.kit.try_roots(Vector2(0.0, -400.0))
	await _wait(0.6)
	_check(not is_instance_valid(first), "The old row of roots did not wither")
	_check(_count(NelvarRootRow) == 1, "%d rows of roots on the map" % _count(NelvarRootRow))
	_check(not caught.is_rooted(), "A Hopper stayed rooted after its row withered")
	# Ряд увядает сам через roots_duration.
	var second := sculptor.kit.root_row()
	await _wait(sculptor.kit.roots_duration + NelvarRootRow.WITHER_TIME)
	_check(not is_instance_valid(second) and _count(NelvarRootRow) == 0,
		"The row of roots stood past %s s" % sculptor.kit.roots_duration)


func _check_palisade() -> void:
	var sculptor := _sculptor()
	sculptor.kit.try_palisade()
	await _wait(0.05)
	_check(sculptor.ability_cooldown_left(&"palisade") == 0.0 and _count(NelvarPalisade) == 0,
		"The Palisade went up with no enemy around")
	var inside := _hopper(Vector2(220.0, 60.0))
	var outside := _hopper(Vector2(0.0, 260.0))
	await _wait(0.05)
	inside.health = 100000.0
	outside.health = 100000.0
	sculptor.kit.try_palisade()
	await _wait(0.3)
	_check(sculptor.is_ability_active(&"palisade") and is_equal_approx(sculptor.ability_speed_scale, 0.0),
		"The Sculptor is not rooted in the stance")
	_check(not _dead(inside), "The Palisade killed before the stance ended")
	var ahead := sculptor.kit._ring_ahead.duplicate()
	_check(ahead.size() == 1, "The Palisade's ring is not made ahead in the stance")
	var health := sculptor.health
	sculptor.take_damage(10.0)
	_check(sculptor.health < health, "The Sculptor is not vulnerable in the stance")
	await _wait(0.45)
	var spike := sculptor.attack_damage(sculptor.kit.palisade_damage_percent)
	_check(is_equal_approx(100000.0 - inside.health, spike),
		"The Palisade did %s to the enemy inside, not %s" % [100000.0 - inside.health, spike])
	_check(is_equal_approx(outside.health, 100000.0), "The Palisade hit past its ring (the ground is squashed)")
	_check(sculptor.ability_cooldown_left(&"palisade") > 12.0, "The Palisade has no cooldown")
	var ring := sculptor.kit.faults()
	_check(ring.size() == 1 and ring[0].closed, "The Palisade did not lay its ring of crack")
	_check(ring == ahead and sculptor.kit._ring_ahead.is_empty(), "The ring laid is not the one made ahead")
	var body := sculptor.body_visual as NelvarSculptorBody
	_check(body.attack == &"palisade_release", "The body does not slam the hammer down (%s)" % body.attack)
	await _wait(1.2)
	_check(_count(NelvarPalisade) == 0, "The Palisade stayed in the world")


## The Palisade takes a mini-boss like any enemy: one spike of its damage, through the
## hurtbox the boss is hit by (its own body is off the Enemies layer).
func _check_palisade_mini_boss() -> void:
	var sculptor := _sculptor()
	var beetle := RHINO_SCENE.instantiate() as NelvarRhinoBeetle
	beetle.position = Vector2(220.0, 60.0)
	beetle.location_number = 1
	_world.add_child(beetle)
	beetle.begin_fight()
	beetle.set_physics_process(false)
	beetle.set_process(false)
	await _wait(0.05)
	var health := beetle.health
	sculptor.kit.try_palisade()
	await _wait(0.8)
	var spike := sculptor.attack_damage(sculptor.kit.palisade_damage_percent)
	_check(is_equal_approx(health - beetle.health, spike),
		"The Palisade did %s to a mini-boss, not one spike of %s" % [health - beetle.health, spike])
	beetle.queue_free()


func _check_mutations() -> void:
	var sculptor := _sculptor()
	for stat: StringName in NelvarSculptor.KIT_STATS:
		_check(NelvarStats.INFO.has(stat), "The Sculptor reads unknown stat %s" % stat)
	sculptor.stats.set_source(&"test", [{"stat": &"hammer_reach", "percent": 30.0}])
	_check(is_equal_approx(sculptor.stats.value(&"hammer_reach"), sculptor.kit.hammer_reach * 1.3),
		"Широкий замах does not lengthen the hammer")
	var air := PLAYER_SCENE.instantiate() as NelvarPlayer
	_world.add_child(air)
	for mutation in NelvarMutationCatalog.all():
		if mutation.id in [&"swift_palisade", &"wide_swing", &"burning_roots"]:
			_check(sculptor.can_mutate(mutation) and not air.can_mutate(mutation), "%s fits the wrong Wanderer" % mutation.id)
		if mutation.id in [&"greed", &"hollow_vortex", &"heavy_paw"]:
			_check(not sculptor.can_mutate(mutation), "The Sculptor gets %s" % mutation.id)


func _check_look() -> void:
	var sculptor := _sculptor()
	var bar := NelvarAbilityBar.new()
	bar.player = sculptor
	_world.add_child(bar)
	_check(bar.visible, "The HUD has no icons for the Sculptor's abilities")
	var body := sculptor.body_visual as NelvarSculptorBody
	await _wait(0.05)
	var frames := body.sprite.sprite_frames
	var missing: Array = []
	for base: StringName in NelvarSculptorBody.FRAMES:
		for view in NelvarSculptorBody.VIEWS:
			var animation := StringName("%s_%d" % [base, view])
			if not frames.has_animation(animation) or frames.get_frame_count(animation) != NelvarSculptorBody.FRAMES[base]:
				missing.append(animation)
	_check(missing.is_empty(), "Animations missing or short: %s" % [missing.slice(0, 5)])
	sculptor.aim_direction = Vector2.DOWN
	await _wait(0.1)
	_check(String(body.sprite.animation) == "idle_%d" % NelvarWandererBody.view_for(Vector2.DOWN),
		"Standing, facing down, the body plays %s" % body.sprite.animation)
	sculptor.take_damage(5.0)
	_check(body.attack == &"hurt", "A hit does not rock the body (%s)" % body.attack)
	sculptor.set_health(0.0)
	await _wait(0.1)
	_check(String(body.sprite.animation).begins_with("death_"), "The body does not crumble dying (%s)" % body.sprite.animation)
