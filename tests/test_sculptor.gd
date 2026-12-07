extends "res://tests/support/enemy_test.gd"
## The Sculptor's attacks and Твердь (GDD §2.4) in a bare world with Hoppers: the hammer
## winds up slowed, then hits the sector ahead (not behind, not past its reach); standing
## still its armour is 40 points higher, at its walking speed not at all, never past the
## limit; it regenerates. The
## ridge of spikes hits along its line, once each, and not past its length; the roots hold
## the enemies in the row (no moving, no push), hurt them every tick, and a new row withers
## the old one. The Palisade does nothing with no enemy around, stands still and vulnerable,
## then kills those inside at once and spares those outside. Mutations of its kit, the
## body's animations and the HUD.
## Run: godot --headless --path . --script tests/test_sculptor.gd

const SCULPTOR_SCENE := preload("res://player/sculptor/sculptor.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_hammer()
	await _check_firmness()
	await _check_spikes()
	await _check_roots()
	await _check_palisade()
	await _check_mutations()
	await _check_look()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d sculptor checks; hammer: windup, sector, reach, stun; firmness: armour by speed, limit, regen; spikes; roots: hold, push, tick, wither; palisade; mutations; look." % _checks)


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


func _check_firmness() -> void:
	var sculptor := _sculptor()
	await _wait(0.05)
	_check(is_equal_approx(sculptor.firmness(), 1.0), "Standing still, the Sculptor is not fully firm")
	# Стоя: 30% своей брони и 40% Тверди.
	var health := sculptor.health
	sculptor.take_damage(10.0)
	_check(is_equal_approx(health - sculptor.health, 10.0 * 0.3),
		"Standing, a hit of 10 took %s, not 3" % (health - sculptor.health))
	# На полной скорости шага Тверди нет; на половине — половина.
	for share: float in [1.0, 0.5, 1.5]:
		sculptor.set("_invulnerability_left", 0.0)
		sculptor.velocity = Vector2.RIGHT * sculptor.stats.value(&"move_speed") * share
		health = sculptor.health
		sculptor.take_damage(10.0)
		var armor := 30.0 + NelvarSculptor.FIRM_ARMOR * clampf(1.0 - share, 0.0, 1.0)
		_check(is_equal_approx(health - sculptor.health, 10.0 * (1.0 - armor / 100.0)),
			"At %s of its speed a hit of 10 took %s" % [share, health - sculptor.health])
	sculptor.velocity = Vector2.ZERO
	# Броня всё равно не выше предела.
	sculptor.stats.set_source(&"test", [{"stat": &"armor", "flat": 60.0}])
	_check(is_equal_approx(sculptor.current_armor(), 130.0), "Твердь does not add to the armour stat")
	sculptor.set("_invulnerability_left", 0.0)
	health = sculptor.health
	sculptor.take_damage(10.0)
	_check(is_equal_approx(health - sculptor.health, 10.0 * (1.0 - NelvarPlayer.MAX_ARMOR / 100.0)),
		"The armour went past its limit")
	sculptor.stats.set_source(&"test", [])
	health = sculptor.health
	await _wait(1.0)
	_check(sculptor.health > health + 0.4, "The Sculptor does not regenerate")
	# Молот без Тверди и слоёв: урон и размах всегда одни.
	var hopper := _hopper(Vector2(100.0, 0.0))
	await _wait(0.05)
	hopper.health = 1.0
	sculptor.kit.try_hammer()
	await _wait(0.45)
	_check(_dead(hopper), "The hammer did not kill a Hopper with 1 HP")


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
	var health := sculptor.health
	sculptor.take_damage(10.0)
	_check(sculptor.health < health, "The Sculptor is not vulnerable in the stance")
	await _wait(0.45)
	_check(_dead(inside), "The Palisade did not kill the enemy inside")
	_check(not _dead(outside), "The Palisade killed past its ring (the ground is squashed)")
	_check(sculptor.ability_cooldown_left(&"palisade") > 12.0, "The Palisade has no cooldown")
	var body := sculptor.body_visual as NelvarSculptorBody
	_check(body.attack == &"palisade_release", "The body does not slam the hammer down (%s)" % body.attack)
	await _wait(1.2)
	_check(_count(NelvarPalisade) == 0, "The Palisade stayed in the world")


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
	var firm := NelvarFirmnessBar.new()
	firm.player = sculptor
	_world.add_child(firm)
	_check(firm.visible, "The HUD hides the Sculptor's Твердь")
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
