extends "res://tests/support/enemy_test.gd"
## The Frostbound's attacks and Стужа (GDD §2.5) in a bare world with Hoppers. The blade slash
## hits everyone in its arc in front and none behind or past its reach, chills by a third
## and takes turns between the blades; two slashes freeze. Full cold freezes an enemy
## (held, in ice), cold slows it and wears off; a blow on a frozen enemy does the shatter
## bonus and thaws it, which guards it from cold for a while; one killed frozen bursts into
## shards that hurt and chill those around, and a frozen neighbour killed by them bursts on.
## The spin hits all around (but not past its radius), chills by two thirds and throws them
## off. The slide carries the body unhurt the way it moves; at its end crystals burst out
## along the path and freeze (even just thawed) everyone in the strip, not those off it. The
## tomb freezes those in its cone toward the cursor, not those beside or behind it, and
## does nothing (no cooldown) with no enemy in the cone. The Only One at full cold takes a
## part of the shatter bonus. Its armour, mutations of its kit, the body's animations and
## the HUD.
## Run: godot --headless --path . --script tests/test_frostbound.gd

const FROSTBOUND_SCENE := preload("res://player/frostbound/frostbound.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_slash()
	await _check_chill()
	await _check_shatter()
	await _check_spin()
	await _check_slide()
	await _check_tomb()
	await _check_mutations()
	await _check_look()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d frostbound checks; slash: arc, reach, chill, sides, freeze; chill: slow, freeze, decay, guard; shatter: bonus, thaw, chain, chilled, boss; spin: around, radius, push; slide: carry, unhurt, crystals, strip; tomb: cone, freeze, empty; mutations; look, tilt." % _checks)


func _frostbound() -> NelvarFrostbound:
	_fresh_world()
	var frostbound := FROSTBOUND_SCENE.instantiate() as NelvarFrostbound
	_world.add_child(frostbound)
	# No keys and no mouse: the test aims and acts itself.
	frostbound.set_process(false)
	frostbound.aim_direction = Vector2.RIGHT
	return frostbound


## A Hopper at `at` with `health`; `still` keeps it sitting (it waits ages to jump), so
## any hold on it is the freeze's.
func _hopper(at: Vector2, still := true, health := 1000.0) -> NelvarEnemy:
	var hopper := HOPPER_SCENE.instantiate() as NelvarHopper
	hopper.position = at
	if still:
		hopper.idle_time_min = 1000.0
		hopper.idle_time_max = 1000.0
	_world.add_child(hopper)
	hopper.max_health = health
	hopper.health = health
	return hopper


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


## Dead or already gone (a freed enemy must not be touched: Godot crashes on it).
func _dead(enemy: Variant) -> bool:
	return not is_instance_valid(enemy) or (enemy as NelvarEnemy).is_dead()


func _cold(enemy: Variant) -> float:
	if not is_instance_valid(enemy):
		return 0.0
	var chill := NelvarChill.of(enemy as Node, false)
	return chill.amount if chill != null else 0.0


func _frozen(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and NelvarChill.frozen(enemy as Node)


func _count(type: Variant) -> int:
	var found := 0
	for node in _world.find_children("*", "", true, false):
		if is_instance_of(node, type):
			found += 1
	return found


func _check_slash() -> void:
	var frostbound := _frostbound()
	var kit := frostbound.kit
	var front := _hopper(Vector2(100.0, 0.0))
	var edge := _hopper(Vector2(60.0, 90.0))
	var behind := _hopper(Vector2(-100.0, 0.0))
	var far := _hopper(Vector2(kit.slash_reach + 60.0, 0.0))
	await _wait(0.05)
	var one := frostbound.attack_damage(kit.slash_damage_percent)
	kit.try_slash(Vector2(400.0, 0.0))
	await physics_frame
	_check(is_equal_approx(1000.0 - front.health, one), "The slash did %s, not %s" % [1000.0 - front.health, one])
	_check(edge.health < 1000.0, "The slash missed the edge of its arc")
	_check(is_equal_approx(behind.health, 1000.0), "The slash hit behind the Frostbound")
	_check(is_equal_approx(far.health, 1000.0), "The slash reached past its reach")
	_check(absf(_cold(front) - kit.slash_chill) < 0.01, "The slash chilled by %s, not %s" % [_cold(front), kit.slash_chill])
	_check(frostbound.ability_cooldown_left(&"slash") == 0.0, "The slash shows a cooldown on the HUD")
	# Перезарядка: второй удар сразу не выходит.
	kit.try_slash(Vector2(400.0, 0.0))
	await physics_frame
	_check(is_equal_approx(1000.0 - front.health, one), "The slash struck again within its cooldown")
	# Два удара замораживают.
	kit.reset_cooldowns()
	kit.try_slash(Vector2(400.0, 0.0))
	await physics_frame
	_check(_frozen(front), "Two slashes did not freeze (cold %s)" % _cold(front))


func _check_chill() -> void:
	var frostbound := _frostbound()
	var hopper := _hopper(Vector2(120.0, 0.0))
	await _wait(0.05)
	var cold := NelvarChill.of(hopper)
	cold.add(0.5, frostbound.freeze_time())
	await physics_frame
	_check(is_equal_approx(hopper.cold_scale, 1.0 - NelvarChill.SLOW * cold.amount),
		"Half cold leaves %s of its speed" % hopper.cold_scale)
	_check(not cold.is_frozen(), "Half cold froze it")
	cold.add(0.6, frostbound.freeze_time())
	await physics_frame
	_check(cold.is_frozen() and hopper.is_held(), "Full cold did not freeze and hold it")
	_check(hopper.cold_scale == 0.0, "A frozen enemy keeps speed")
	await _wait(frostbound.freeze_time() + 0.1)
	_check(not cold.is_frozen() and is_instance_valid(cold), "The freeze did not end in time")
	cold.add(0.5, frostbound.freeze_time())
	_check(cold.amount == 0.0, "Cold took right after a thaw")
	await _wait(NelvarChill.GUARD + 0.1)
	_check(not is_instance_valid(cold) or cold.amount == 0.0, "Cold stayed after a thaw")
	_check(is_equal_approx(hopper.cold_scale, 1.0), "The speed did not come back after the cold")
	# Спад: через DECAY_DELAY холод тает.
	cold = NelvarChill.of(hopper)
	cold.add(0.4, frostbound.freeze_time())
	await _wait(NelvarChill.DECAY_DELAY - 0.2)
	_check(is_equal_approx(cold.amount, 0.4), "The cold wore off too soon (%s)" % cold.amount)
	await _wait(1.0)
	_check(cold.amount < 0.35, "The cold does not wear off (%s)" % cold.amount)
	await _wait(2.0)
	_check(not is_instance_valid(cold), "The chill stayed on with no cold")
	_check(is_equal_approx(hopper.modulate.r, 1.0), "The enemy stayed blue")


func _check_shatter() -> void:
	var frostbound := _frostbound()
	var kit := frostbound.kit
	var hopper := _hopper(Vector2(150.0, 0.0))
	await _wait(0.05)
	NelvarChill.of(hopper).freeze(5.0)
	var slash := frostbound.attack_damage(kit.slash_damage_percent)
	kit.try_slash(Vector2(400.0, 0.0))
	await physics_frame
	_check(is_equal_approx(1000.0 - hopper.health, slash * kit.shatter_multiplier),
		"The slash did %s to a frozen enemy, not %s" % [1000.0 - hopper.health, slash * kit.shatter_multiplier])
	await physics_frame
	_check(not _frozen(hopper) and not hopper.is_held(), "The blow did not thaw it")
	_check(_cold(hopper) == 0.0, "A shattered enemy took the blow's cold")
	# Цепь: убитый замёрзшим разлетается, осколки убивают замёрзшего соседа, тот — следующего.
	frostbound = _frostbound()
	kit = frostbound.kit
	var first := _hopper(Vector2(150.0, 0.0), true, 1.0)
	var second := _hopper(Vector2(230.0, 0.0), true, 1.0)
	var third := _hopper(Vector2(310.0, 0.0), true, 1.0)
	var bystander := _hopper(Vector2(230.0, 30.0), true, 1000.0)
	var lonely := _hopper(Vector2(600.0, 0.0), true, 1.0)
	await _wait(0.05)
	for hopper_frozen in [first, second, third, lonely]:
		NelvarChill.of(hopper_frozen).freeze(5.0)
	NelvarFrostboundHits.strike(frostbound, first, 5.0, 0.0)
	await _wait(0.5)
	_check(_dead(first) and _dead(second) and _dead(third), "The shatter did not run down the chain")
	_check(not _dead(lonely), "The shatter reached a frozen enemy far away")
	_check(is_instance_valid(bystander) and bystander.health < 1000.0 and _cold(bystander) > 0.0,
		"The shards did not hurt and chill the one beside")
	# Убитый на сильном холоде (не замёрзший) разлетается вполсилы; на слабом — нет.
	frostbound = _frostbound()
	kit = frostbound.kit
	var chilled := _hopper(Vector2(150.0, 0.0), true, 1.0)
	var near_chilled := _hopper(Vector2(200.0, 0.0), true, 1000.0)
	var cool := _hopper(Vector2(150.0, 400.0), true, 1.0)
	var near_cool := _hopper(Vector2(200.0, 400.0), true, 1000.0)
	await _wait(0.05)
	NelvarChill.of(chilled).add(kit.chilled_shatter_threshold, frostbound.freeze_time())
	NelvarChill.of(cool).add(kit.chilled_shatter_threshold * 0.5, frostbound.freeze_time())
	NelvarFrostboundHits.strike(frostbound, chilled, 5.0, 0.0)
	NelvarFrostboundHits.strike(frostbound, cool, 5.0, 0.0)
	await _wait(0.3)
	var half := frostbound.attack_damage(kit.shatter_percent) * kit.chilled_shatter_share
	_check(_dead(chilled) and is_instance_valid(near_chilled) and is_equal_approx(1000.0 - near_chilled.health, half),
		"A chilled kill's shards did %s, not %s" % [1000.0 - near_chilled.health if is_instance_valid(near_chilled) else -1.0, half])
	_check(_dead(cool) and is_instance_valid(near_cool) and is_equal_approx(near_cool.health, 1000.0),
		"An enemy killed on light cold burst into shards")


func _check_spin() -> void:
	var frostbound := _frostbound()
	var kit := frostbound.kit
	var around: Array[NelvarEnemy] = [_hopper(Vector2(100.0, 0.0)), _hopper(Vector2(-110.0, 20.0)),
		_hopper(Vector2(0.0, 120.0)), _hopper(Vector2(30.0, -100.0))]
	var far := _hopper(Vector2(kit.spin_radius + 70.0, 0.0))
	await _wait(0.05)
	var damage := frostbound.attack_damage(kit.spin_damage_percent)
	var places: Array[Vector2] = []
	for enemy in around:
		places.append(enemy.global_position)
	kit.try_spin(Vector2(400.0, 0.0))
	await physics_frame
	for enemy in around:
		_check(is_equal_approx(1000.0 - enemy.health, damage),
			"The spin did %s at %s, not %s" % [1000.0 - enemy.health, enemy.global_position, damage])
		_check(absf(_cold(enemy) - kit.spin_chill) < 0.01, "The spin chilled by %s" % _cold(enemy))
	_check(is_equal_approx(far.health, 1000.0), "The spin reached past its radius")
	_check(frostbound.ability_cooldown_left(&"spin") > 0.0, "The spin has no cooldown")
	await _wait(0.3)
	var pushed := 0
	for i in around.size():
		if around[i].global_position.length() > places[i].length() + 10.0:
			pushed += 1
	_check(pushed == around.size(), "The spin threw off %d of %d" % [pushed, around.size()])


func _check_slide() -> void:
	var frostbound := _frostbound()
	var kit := frostbound.kit
	var start := frostbound.global_position
	var on_path := _hopper(Vector2(120.0, 30.0))
	var at_end := _hopper(Vector2(kit.slide_distance + 40.0, 0.0))
	var off_path := _hopper(Vector2(120.0, 140.0))
	var thawed := _hopper(Vector2(60.0, -20.0))
	await _wait(0.05)
	NelvarChill.of(thawed).freeze(0.05)
	await _wait(0.1)
	var health := frostbound.health
	kit.try_slide(Vector2.RIGHT)
	_check(kit.is_active(&"slide") and frostbound.is_airborne(), "The slide did not start")
	await physics_frame
	frostbound.take_damage(30.0)
	_check(is_equal_approx(frostbound.health, health), "Sliding, the Frostbound was hurt")
	_check(is_equal_approx(on_path.health, 1000.0), "The crystals came before the slide ended")
	await _wait(kit.slide_time + NelvarSlideCrystals.DELAY + 0.1)
	var went := frostbound.global_position.x - start.x
	_check(absf(went - kit.slide_distance) < 40.0, "The slide carried the body %s, not %s" % [went, kit.slide_distance])
	_check(not frostbound.is_airborne() and frostbound.ability_cooldown_left(&"slide") > 0.0,
		"The slide did not end with a cooldown")
	var damage := frostbound.attack_damage(kit.crystal_damage_percent)
	for enemy in [on_path, at_end, thawed]:
		_check(_frozen(enemy), "The crystals did not freeze the one at %s" % (enemy as Node2D).global_position)
	_check(is_equal_approx(1000.0 - on_path.health, damage), "The crystals did %s, not %s" % [1000.0 - on_path.health, damage])
	_check(is_equal_approx(off_path.health, 1000.0) and not _frozen(off_path), "The crystals hit off the path")
	_check(NelvarSlideCrystals.in_strip(Vector2(100.0, 25.0), Vector2.ZERO, Vector2(200.0, 0.0), 60.0)
		and not NelvarSlideCrystals.in_strip(Vector2(100.0, 35.0), Vector2.ZERO, Vector2(200.0, 0.0), 60.0),
		"The strip does not count depth double")
	await _wait(NelvarSlideCrystals.GROW + NelvarSlideCrystals.STAND + NelvarSlideCrystals.CRUMBLE)
	_check(_count(NelvarSlideCrystals) == 0, "The crystals did not crumble")


func _check_tomb() -> void:
	var frostbound := _frostbound()
	var kit := frostbound.kit
	# Без врагов в веере ничего не выходит.
	var aside := _hopper(Vector2(0.0, 150.0))
	var behind := _hopper(Vector2(-200.0, 0.0))
	await _wait(0.05)
	kit.try_tomb(Vector2(400.0, 0.0))
	await physics_frame
	_check(frostbound.ability_cooldown_left(&"tomb") == 0.0 and _count(NelvarIceTomb) == 0,
		"The tomb went off with no enemy in its cone")
	var near := _hopper(Vector2(120.0, 0.0))
	var far_in := _hopper(Vector2(kit.tomb_range - 40.0, 40.0))
	var past := _hopper(Vector2(kit.tomb_range + 60.0, 0.0))
	await _wait(0.05)
	kit.try_tomb(Vector2(400.0, 0.0))
	await physics_frame
	_check(_frozen(near) and _frozen(far_in), "The tomb did not freeze those in its cone")
	_check(near.health < 1000.0, "The tomb did no damage")
	_check(not _frozen(aside) and not _frozen(behind) and not _frozen(past), "The tomb froze outside its cone")
	_check(frostbound.ability_cooldown_left(&"tomb") > 0.0, "The tomb has no cooldown")
	var cold := NelvarChill.of(near, false)
	_check(cold != null and cold.frozen_left() > kit.tomb_freeze - 0.1, "The tomb froze for %s, not %s" % [
		cold.frozen_left() if cold != null else 0.0, kit.tomb_freeze])
	await _wait(NelvarIceTomb.SPREAD + NelvarIceTomb.MELT + 0.1)
	_check(_count(NelvarIceTomb) == 0, "The tomb's frost did not melt")


func _check_mutations() -> void:
	var frostbound := _frostbound()
	await _wait(0.05)
	for stat: StringName in NelvarFrostbound.KIT_STATS:
		_check(NelvarStats.INFO.has(stat), "The Frostbound reads unknown stat %s" % stat)
	var health := frostbound.health
	frostbound.take_damage(10.0)
	_check(is_equal_approx(health - frostbound.health, 9.0), "A hit of 10 took %s, not 9" % (health - frostbound.health))
	frostbound.stats.set_source(&"test", [{"stat": &"shatter_damage", "percent": 60.0}])
	_check(is_equal_approx(frostbound.shatter_multiplier(), 1.0 + (frostbound.kit.shatter_multiplier - 1.0) * 1.6),
		"Хрупкий лёд does not strengthen the shatter")
	_check(is_equal_approx(frostbound.boss_shatter_multiplier(),
		1.0 + (frostbound.shatter_multiplier() - 1.0) * frostbound.kit.boss_shatter_share),
		"The Only One's shatter bonus is not a share of the shatter's")
	frostbound.stats.set_source(&"test", [{"stat": &"slash_reach", "percent": 30.0}])
	var reach := frostbound.stats.value(&"slash_reach")
	var hopper := _hopper(Vector2(frostbound.kit.slash_reach + 20.0, 0.0))
	await _wait(0.05)
	frostbound.kit.try_slash(Vector2(400.0, 0.0))
	await physics_frame
	_check(is_equal_approx(reach, frostbound.kit.slash_reach * 1.3) and hopper.health < 1000.0,
		"Длинные клинки do not reach farther")
	var air := PLAYER_SCENE.instantiate() as NelvarPlayer
	_world.add_child(air)
	for mutation in NelvarMutationCatalog.all():
		if mutation.id in [&"brittle_ice", &"long_blades", &"swift_tomb"]:
			_check(frostbound.can_mutate(mutation) and not air.can_mutate(mutation), "%s fits the wrong Wanderer" % mutation.id)
		if mutation.id in [&"greed", &"hollow_vortex", &"wide_swing"]:
			_check(not frostbound.can_mutate(mutation), "The Frostbound gets %s" % mutation.id)


func _check_look() -> void:
	var frostbound := _frostbound()
	var bar := NelvarAbilityBar.new()
	bar.player = frostbound
	_world.add_child(bar)
	_check(bar.visible, "The HUD has no icons for the Frostbound's abilities")
	var body := frostbound.body_visual as NelvarFrostboundBody
	await _wait(0.05)
	var frames := body.sprite.sprite_frames
	var missing: Array = []
	for base: StringName in NelvarFrostboundBody.FRAMES:
		for view in NelvarFrostboundBody.VIEWS:
			var animation := StringName("%s_%d" % [base, view])
			if not frames.has_animation(animation) or frames.get_frame_count(animation) != NelvarFrostboundBody.FRAMES[base]:
				missing.append(animation)
	_check(missing.is_empty(), "Animations missing or short: %s" % [missing.slice(0, 5)])
	frostbound.kit.try_slash(Vector2(300.0, 0.0))
	await _wait(0.05)
	_check(body.attack == &"slash_r", "The body plays %s on the first slash" % body.attack)
	# Перезарядки идут в _process, а он у теста выключен.
	frostbound.kit.reset_cooldowns()
	await _wait(0.3)
	frostbound.kit.try_slash(Vector2(300.0, 0.0))
	await _wait(0.05)
	_check(body.attack == &"slash_l", "The second slash is not from the other blade (%s)" % body.attack)
	await _wait(0.4)
	frostbound.kit.try_spin(Vector2(300.0, 0.0))
	await _wait(0.05)
	_check(body.attack == &"spin", "Spinning, the body plays %s" % body.attack)
	await _wait(0.4)
	frostbound.kit.try_slide(Vector2.RIGHT)
	await _wait(0.05)
	_check(body.attack == &"slide", "Sliding, the body plays %s" % body.attack)
	await _wait(0.4)
	_hopper(frostbound.global_position + Vector2(150.0, 0.0))
	await _wait(0.05)
	frostbound.kit.try_tomb(frostbound.global_position + Vector2(300.0, 0.0))
	await _wait(0.05)
	_check(body.attack == &"tomb", "Casting the tomb, the body plays %s" % body.attack)
	await _wait(1.0)
	frostbound.aim_direction = Vector2.DOWN
	await _wait(0.1)
	_check(String(body.sprite.animation) == "idle_%d" % NelvarWandererBody.view_for(Vector2.DOWN),
		"Standing, facing down, the body plays %s" % body.sprite.animation)
	# Наклон — плавный: сначала промежуточные кадры, потом ходьба; отпустил — обратно так же.
	Input.action_press(&"move_right")
	await _wait(0.06)
	_check(String(body.sprite.animation).begins_with("tilt_") and body.tilt() > 0.0 and body.tilt() < 1.0,
		"Starting to move, the body snaps to %s (lean %s)" % [body.sprite.animation, body.tilt()])
	await _wait(NelvarSheetBody.TILT_TIME)
	_check(String(body.sprite.animation).begins_with("move_"), "Moving, the body plays %s" % body.sprite.animation)
	Input.action_release(&"move_right")
	await _wait(0.06)
	_check(String(body.sprite.animation).begins_with("tilt_"), "Stopping, the body snaps to %s" % body.sprite.animation)
	await _wait(NelvarSheetBody.TILT_TIME + 0.1)
	_check(String(body.sprite.animation).begins_with("idle_"), "Stopped, the body plays %s" % body.sprite.animation)
	# Наклон — туда, куда он идёт относительно взгляда: пятится — назад, вбок — вбок.
	frostbound.aim_direction = Vector2.RIGHT
	for way: Array in [[&"move_left", "move_b_", "tilt_b_"], [&"move_down", "move_r_", "tilt_r_"],
			[&"move_up", "move_l_", "tilt_l_"], [&"move_right", "move_%d" % NelvarWandererBody.view_for(Vector2.RIGHT), "tilt_"]]:
		Input.action_press(way[0])
		await _wait(0.06)
		_check(String(body.sprite.animation).begins_with(way[2]),
			"Starting %s while looking right, the body leans as %s" % [way[0], body.sprite.animation])
		await _wait(NelvarSheetBody.TILT_TIME)
		_check(String(body.sprite.animation).begins_with(way[1]),
			"Going %s while looking right, the body plays %s" % [way[0], body.sprite.animation])
		Input.action_release(way[0])
		await _wait(NelvarSheetBody.TILT_TIME + 0.1)
	frostbound.take_damage(5.0)
	_check(body.attack == &"hurt", "A hit does not rock the body (%s)" % body.attack)
	frostbound.set_health(0.0)
	await _wait(0.1)
	_check(String(body.sprite.animation).begins_with("death_"), "The body does not shatter dying (%s)" % body.sprite.animation)
