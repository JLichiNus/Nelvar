extends "res://tests/support/enemy_test.gd"
## Напор Вихря (GDD §2.2.3) on the real player in a bare world: it builds up while the
## Wanderer moves fast enough on the ground, dies down when it stands or crawls, holds in
## flight, a hit knocks some out; it speeds the shots and the step up, and the wind wave
## takes it all and hits harder and wider. The Soul Devourer has none.
## Run: godot --headless --path . --script tests/test_momentum.gd

const DEVOURER_SCENE := preload("res://player/soul_devourer/soul_devourer.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_build_up()
	await _check_flight()
	await _check_hit()
	await _check_bonuses()
	await _check_wave()
	await _check_devourer()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d momentum checks; build-up, decay, flight, hit, shots, speed, wave, devourer." % _checks)


## The player, its own frames stopped: the test sets its speed and runs Напор itself.
func _player() -> NelvarPlayer:
	_fresh_world()
	var player := _add_player(Vector2.ZERO)
	await process_frame
	player.set_process(false)
	player.set_physics_process(false)
	player.aim_direction = Vector2.RIGHT
	return player


func _check_build_up() -> void:
	var player := await _player()
	var momentum := player.momentum
	_check(momentum != null and is_zero_approx(momentum.value), "Напор does not start at 0")
	var walk := player.stats.value(&"move_speed")
	player.velocity = Vector2(walk, 0.0)
	momentum.update(1.0)
	_check(is_equal_approx(momentum.value, NelvarPlayerMomentum.GAIN),
		"A second of walking gave %s Напор" % momentum.value)
	momentum.update(10.0)
	_check(is_equal_approx(momentum.value, NelvarPlayerMomentum.MAXIMUM), "Напор went past its maximum")
	# Slower than MOVING_SHARE of the step: it dies down.
	player.velocity = Vector2(walk * NelvarPlayerMomentum.MOVING_SHARE * 0.9, 0.0)
	momentum.update(1.0)
	_check(is_equal_approx(momentum.value, NelvarPlayerMomentum.MAXIMUM - NelvarPlayerMomentum.DECAY),
		"Crawling left %s Напор" % momentum.value)
	player.velocity = Vector2.ZERO
	momentum.update(10.0)
	_check(is_zero_approx(momentum.value), "Standing did not put Напор out (%s)" % momentum.value)


func _check_flight() -> void:
	var player := await _player()
	var momentum := player.momentum
	momentum.set_value(50.0)
	player._try_speed_boost()
	player.velocity = Vector2.ZERO
	momentum.update(1.0)
	_check(is_equal_approx(momentum.value, 50.0), "Напор changed in flight standing (%s)" % momentum.value)
	player.velocity = Vector2(player.stats.value(&"move_speed") * 1.5, 0.0)
	momentum.update(1.0)
	_check(is_equal_approx(momentum.value, 50.0), "Напор built up in flight (%s)" % momentum.value)


func _check_hit() -> void:
	var player := await _player()
	var momentum := player.momentum
	var spent: Array = []
	momentum.spent.connect(func(amount: float, by_hit: bool) -> void: spent.append([amount, by_hit]))
	momentum.set_value(50.0)
	player.take_damage(5.0)
	_check(is_equal_approx(momentum.value, 50.0 - NelvarPlayerMomentum.HIT_LOSS),
		"A hit left %s Напор" % momentum.value)
	_check(spent.size() == 1 and is_equal_approx(spent[0][0], NelvarPlayerMomentum.HIT_LOSS) and spent[0][1],
		"A hit told the bar %s" % [spent])
	# Invulnerable: no hit, no loss.
	player.take_damage(5.0)
	_check(is_equal_approx(momentum.value, 50.0 - NelvarPlayerMomentum.HIT_LOSS),
		"A hit while invulnerable took Напор")


func _check_bonuses() -> void:
	var player := await _player()
	var momentum := player.momentum
	var cooldown := player.stats.value(&"primary_cooldown")
	player.attacks.try_primary()
	_check(is_equal_approx(player.attacks._primary_cooldown_left, cooldown),
		"Without Напор the shot waits %s, not %s" % [player.attacks._primary_cooldown_left, cooldown])
	player.attacks.reset_cooldowns()
	momentum.set_value(NelvarPlayerMomentum.MAXIMUM)
	player.attacks.try_primary()
	var expected := cooldown / (1.0 + NelvarPlayerMomentum.FIRE_RATE_BONUS)
	_check(is_equal_approx(player.attacks._primary_cooldown_left, expected),
		"At full Напор the shot waits %s, not %s" % [player.attacks._primary_cooldown_left, expected])
	_check(is_equal_approx(momentum.speed_multiplier(), 1.0 + NelvarPlayerMomentum.SPEED_BONUS),
		"Full Напор speeds the step by %s" % momentum.speed_multiplier())
	# The step itself: one physics frame from standing, held at the target speed.
	player.set_physics_process(true)
	Input.action_press(&"move_right")
	await _settle(player)
	Input.action_release(&"move_right")
	var speed := player.velocity.length()
	var target := player.stats.value(&"move_speed") * (1.0 + NelvarPlayerMomentum.SPEED_BONUS)
	_check(absf(speed - target) < 1.0, "At full Напор the Wanderer walks at %s, not %s" % [speed, target])
	_clear_attacks(player)


func _settle(player: NelvarPlayer) -> void:
	for i in 30:
		player.momentum.set_value(NelvarPlayerMomentum.MAXIMUM)
		await physics_frame


func _clear_attacks(player: NelvarPlayer) -> void:
	for node in _world.get_children():
		if node != player:
			node.queue_free()


func _waves() -> Array[NelvarWindWave]:
	var waves: Array[NelvarWindWave] = []
	for node in _world.get_children():
		if node is NelvarWindWave and not node.is_queued_for_deletion():
			waves.append(node)
	return waves


func _check_wave() -> void:
	var player := await _player()
	var momentum := player.momentum
	var plain := player.attacks.damage(player.attacks.wave_damage_percent, &"wave_damage")
	player.attacks.try_wave()
	var waves := _waves()
	_check(waves.size() == 1 and is_equal_approx(waves[0].damage, plain)
		and is_equal_approx(waves[0].size_multiplier, 1.0),
		"A wave without Напор is not the usual one")
	for wave in waves:
		wave.queue_free()
	player.attacks.reset_cooldowns()
	momentum.set_value(NelvarPlayerMomentum.MAXIMUM)
	player.attacks.try_wave()
	waves = _waves()
	_check(waves.size() == 1 and is_equal_approx(waves[0].damage, plain * (1.0 + NelvarPlayerMomentum.WAVE_DAMAGE_BONUS))
		and is_equal_approx(waves[0].size_multiplier, 1.0 + NelvarPlayerMomentum.WAVE_SIZE_BONUS),
		"A wave at full Напор: %s" % [waves.map(func(w: NelvarWindWave) -> Array: return [w.damage, w.size_multiplier])])
	_check(is_zero_approx(momentum.value), "The wave left %s Напор" % momentum.value)


func _check_devourer() -> void:
	_fresh_world()
	var devourer := DEVOURER_SCENE.instantiate() as NelvarSoulDevourer
	_world.add_child(devourer)
	await process_frame
	_check(devourer.momentum == null, "The Soul Devourer has Напор")
