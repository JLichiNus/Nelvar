extends "res://tests/support/enemy_test.gd"
## The Soul Devourer's attacks and souls (GDD §2.3) in a bare world with held Hoppers:
## the flame swipe hits and feeds, a kill sends a soul; the brand goes off after its delay
## and a kill by it gives a soul more; the dash carries the body, spares it, hits on the
## way and leaves a trail that burns; Exodus winds up slowed, spends whole souls up to 30 and
## hits each enemy once per ray — all of them from inside one; no souls, no Exodus. Souls
## burn out near enemies without hits, a hit knocks one out and it can be taken back.
## Melee: armor, a soul taken heals, a soul knocked out once per gap, a sitting Hopper
## harmless, the swipe stuns (once per gap) and turns bubbles back.
## Run: godot --headless --path . --script tests/test_devourer.gd

const DEVOURER_SCENE := preload("res://player/soul_devourer/soul_devourer.tscn")
const HOPPER_SCENE := preload("res://enemies/hopper/hopper.tscn")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _check_swipe()
	await _check_brand()
	await _check_dash()
	await _check_exodus()
	await _check_souls()
	await _check_mutations()
	await _check_melee()
	await _check_look()
	if is_instance_valid(_world):
		_world.free()
	_finish("%d devourer checks; swipe, brand, dash and trail, exodus, souls: feed, kill, bonus, burnout, drop; mutations; melee: armor, heal, stun, bubbles; look: wisps, light, flight, hit, death." % _checks)


func _devourer() -> NelvarSoulDevourer:
	_fresh_world()
	var devourer := DEVOURER_SCENE.instantiate() as NelvarSoulDevourer
	_world.add_child(devourer)
	# No keys and no mouse: the test aims and acts itself (its _process would aim at the
	# mouse and run the cooldowns).
	devourer.set_process(false)
	devourer.aim_direction = Vector2.RIGHT
	return devourer


## A Hopper at `at`, held still for the whole case.
func _hopper(at: Vector2) -> NelvarEnemy:
	var hopper := HOPPER_SCENE.instantiate() as NelvarEnemy
	hopper.position = at
	_world.add_child(hopper)
	hopper.apply_hold(60.0)
	return hopper


func _wait(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _count(type: Variant) -> int:
	return _world.get_children().filter(func(node: Node) -> bool: return is_instance_of(node, type)).size()


func _check_swipe() -> void:
	var devourer := _devourer()
	var hopper := _hopper(Vector2(56.0, -24.0))
	var behind := _hopper(Vector2(-60.0, -24.0))
	await _wait(0.05)
	var expected := devourer.base_damage() * devourer.kit.swipe_damage_percent / 100.0
	devourer.kit.try_swipe()
	await _wait(0.05)
	_check(is_equal_approx(hopper.health, hopper.max_health - expected),
		"The swipe did %s, not %s" % [hopper.max_health - hopper.health, expected])
	_check(is_equal_approx(behind.health, behind.max_health), "The swipe hit behind the Devourer")
	_check(is_equal_approx(devourer.souls, 0.5), "A swipe that did not kill gave %s souls" % devourer.souls)
	_check(devourer.ability_cooldown_left(&"swipe") == 0.0, "The swipe shows a cooldown on the HUD")
	var body := devourer.body_visual as NelvarSoulDevourerBody
	_check(body.attack in [&"swipe_r", &"swipe_l"] and String(body.sprite.animation).begins_with(String(body.attack)),
		"The body plays %s on a swipe" % body.sprite.animation)
	devourer.kit.try_swipe()
	await _wait(0.02)
	_check(is_equal_approx(hopper.health, hopper.max_health - expected), "The swipe went again during its cooldown")
	hopper.health = 1.0
	devourer.reset_cooldowns()
	devourer.kit.try_swipe()
	await _wait(0.05)
	_check(hopper.is_dead(), "The swipe did not kill a Hopper with 1 HP")
	_check(is_equal_approx(devourer.souls, 1.5), "A kill by the swipe left %s souls, not 1.5" % devourer.souls)
	_check(_count(NelvarSoul) == 1, "A kill sent %d souls flying" % _count(NelvarSoul))
	await _wait(1.0)
	_check(_count(NelvarSoul) == 0 and is_equal_approx(devourer.souls, 1.5),
		"The flying soul did not reach the Devourer or counted twice (%s souls)" % devourer.souls)
	_check(_count(NelvarFlameSwipe) == 0, "A swipe stayed in the world")


func _check_brand() -> void:
	var devourer := _devourer()
	var hopper := _hopper(Vector2(200.0, 0.0))
	await _wait(0.05)
	hopper.health = 30.0
	devourer.kit.try_brand(Vector2(200.0, 0.0))
	await _wait(0.2)
	_check(is_equal_approx(hopper.health, 30.0), "The brand went off before its delay")
	await _wait(0.35)
	_check(hopper.is_dead(), "The brand did not kill a Hopper with 30 HP")
	_check(is_equal_approx(devourer.souls, 2.0), "A kill by the brand gave %s souls, not 2" % devourer.souls)
	var far := _hopper(Vector2(600.0, 0.0))
	devourer.reset_cooldowns()
	devourer.kit.try_brand(Vector2(600.0, 0.0))
	await _wait(0.6)
	_check(is_equal_approx(far.health, far.max_health), "The brand went past its range")
	await _wait(3.0)
	_check(_count(NelvarBrand) == 0, "A brand stayed in the world after its scorch cooled")


func _check_dash() -> void:
	var devourer := _devourer()
	var hopper := _hopper(Vector2(110.0, 0.0))
	await _wait(0.05)
	devourer.god_mode = false
	devourer.kit.try_dash()
	await _wait(0.03)
	_check(devourer.kit.is_dashing() and devourer.is_ability_active(&"dash"), "The dash did not start")
	_check(devourer.is_airborne(), "The dash does not carry the Devourer over the ground")
	var health := devourer.health
	devourer.take_damage(10.0)
	_check(is_equal_approx(devourer.health, health), "The Devourer was hurt mid-dash")
	await _wait(0.25)
	_check(not devourer.kit.is_dashing(), "The dash did not end")
	_check(absf(devourer.global_position.x - devourer.kit.dash_distance) < 40.0,
		"The dash went %s, not about %s" % [devourer.global_position.x, devourer.kit.dash_distance])
	var dash_damage := devourer.base_damage() * devourer.kit.dash_damage_percent / 100.0
	_check(hopper.health <= hopper.max_health - dash_damage + 0.01, "The dash did not hit the Hopper on its way")
	_check(is_equal_approx(devourer.souls, 0.5), "A dash hit gave %s souls" % devourer.souls)
	_check(devourer.ability_cooldown_left(&"dash") > 0.0, "The dash has no cooldown")
	_check(_count(NelvarAshTrail) == 1, "The dash left no burning trail")
	var after_dash := hopper.health
	await _wait(1.1)
	_check(hopper.health < after_dash, "The trail did not burn the Hopper standing in it")
	_check(is_equal_approx(devourer.souls, 0.5), "The burning trail fed souls (%s)" % devourer.souls)
	await _wait(2.6)
	_check(_count(NelvarAshTrail) == 0, "The trail did not burn out")


func _check_exodus() -> void:
	var devourer := _devourer()
	devourer.god_mode = true
	devourer.kit.try_exodus()
	await _wait(0.05)
	_check(devourer.ability_cooldown_left(&"exodus") == 0.0 and _count(NelvarExodus) == 0,
		"Exodus went off with no souls")
	var inside := _hopper(Vector2.ZERO)
	var far := _hopper(Vector2(300.0, 0.0))
	inside.health = 1000.0
	far.health = 1000.0
	# More souls than one Exodus lets out: 30 fly, the rest stay.
	devourer.souls = 36.5
	var ray := devourer.attack_damage(devourer.kit.ray_damage_percent)
	var released := []
	devourer.kit.try_exodus()
	var exodus := _world.get_children().filter(func(node: Node) -> bool: return node is NelvarExodus)[0] as NelvarExodus
	exodus.released.connect(func(_rays: int) -> void: released.append(exodus.get("_rays").map(
		func(r: Dictionary) -> Vector2: return r.dir * r.scale)))
	await _wait(0.1)
	_check(devourer.is_ability_active(&"exodus") and is_equal_approx(devourer.ability_speed_scale, 0.35),
		"Exodus does not wind up slowed")
	var body := devourer.body_visual as NelvarSoulDevourerBody
	_check(body.attack == &"exodus", "The body does not curl up winding Exodus up (%s)" % body.attack)
	_check(is_equal_approx(devourer.souls, 36.5), "Exodus spent the souls before the wind-up ended")
	devourer.kit.try_swipe()
	_check(devourer.kit.get("_cooldowns")[&"swipe"] == 0.0, "The Devourer swiped while winding up")
	await _wait(0.9)
	_check(is_equal_approx(devourer.souls, 6.5), "Exodus left %s souls, not 6.5 past its 30" % devourer.souls)
	_check(body.attack == &"exodus_release", "The body does not open up releasing Exodus (%s)" % body.attack)
	# Rays go evenly round the ground: on the screen they end on an ellipse half as tall as wide.
	var ellipse := not released.is_empty() and (released[0] as Array).all(func(v: Vector2) -> bool:
		return is_equal_approx(v.x * v.x + v.y * v.y / 0.25, 1.0))
	_check(ellipse and (released[0][0] as Vector2).is_equal_approx(Vector2.RIGHT),
		"The rays do not spread on an ellipse from the aim: %s" % [released])
	_check(is_equal_approx(devourer.ability_speed_scale, 1.0), "The Devourer stayed slowed")
	_check(is_equal_approx(inside.health, 1000.0 - ray * 30.0),
		"From inside an enemy %s rays hit, not 30" % ((1000.0 - inside.health) / ray))
	_check(devourer.ability_cooldown_left(&"exodus") > 12.0, "Exodus has no cooldown")
	# The rays reach the far one later (it stands 300 away).
	await _wait(0.5)
	# 30 rays go close together: a few catch the far one, each once, far fewer than inside.
	var far_hits := (1000.0 - far.health) / ray
	_check(far_hits >= 1.0 and far_hits <= 5.0 and is_equal_approx(far_hits, roundf(far_hits)),
		"Rays hit a far enemy %s times" % far_hits)
	_check(is_equal_approx(devourer.souls, 6.5), "Ray hits fed souls")
	await _wait(0.6)
	_check(_count(NelvarExodus) == 0, "Exodus stayed in the world")
	_check(body.attack == &"", "The body did not go back to idle after Exodus (%s)" % body.attack)


func _check_souls() -> void:
	var devourer := _devourer()
	var hopper := _hopper(Vector2(400.0, 0.0))
	await _wait(0.05)
	devourer.souls = NelvarSoulDevourer.MAX_SOULS + 5.0
	_check(is_equal_approx(devourer.souls, NelvarSoulDevourer.MAX_SOULS), "Souls went past the maximum")
	devourer.souls = 5.0
	_check(is_equal_approx(devourer.attack_damage(100.0), devourer.base_damage() * 1.05),
		"5 souls do not add 5% damage")
	_check(is_equal_approx(devourer.run.player.souls, 5.0), "The souls are not kept in the run")
	devourer.set("_since_hit", NelvarSoulDevourer.BURNOUT_DELAY + 0.1)
	_check(devourer.is_burning_out(), "No burnout with an enemy near and no hits")
	await _wait(1.15)
	_check(is_equal_approx(devourer.souls, 3.0), "Burnout left %s souls, not 3" % devourer.souls)
	hopper.queue_free()
	await _wait(1.2)
	_check(is_equal_approx(devourer.souls, 3.0), "Souls burnt out with no enemy near")
	devourer.take_damage(10.0, Vector2(100.0, 0.0))
	await _wait(0.05)
	_check(is_equal_approx(devourer.souls, 2.0), "A hit did not knock a soul out (%s left)" % devourer.souls)
	_check(_count(NelvarSoul) == 1, "The knocked-out soul is not on the ground")
	# It walks over to the soul (it may have landed out of the pull's reach).
	await _wait(0.4)
	for soul in _world.get_children().filter(func(node: Node) -> bool: return node is NelvarSoul):
		devourer.global_position = (soul as Node2D).global_position
	await _wait(0.6)
	_check(is_equal_approx(devourer.souls, 3.0), "The knocked-out soul was not taken back (%s)" % devourer.souls)


# Its own mutations (GDD §3.5) change its abilities and souls; it heals for kills by itself.
func _check_mutations() -> void:
	var devourer := _devourer()
	await _wait(0.05)
	devourer.health = 50.0
	devourer.register_kill()
	_check(is_equal_approx(devourer.health, 50.0 + NelvarSoulDevourer.KILL_HEAL), "No innate heal for a kill")
	devourer.stats.set_source(&"test", [
		{"stat": &"swipe_cooldown", "percent": -50.0}, {"stat": &"dash_distance", "percent": 100.0},
		{"stat": &"brand_cooldown", "percent": 50.0}, {"stat": &"exodus_rays", "flat": 10.0},
		{"stat": &"soul_power", "percent": 100.0}, {"stat": &"soul_heal", "percent": 100.0},
		{"stat": &"souls_lost", "flat": 1.0}, {"stat": &"burnout_delay", "percent": -50.0}])
	devourer.souls = 10.0
	_check(is_equal_approx(devourer.attack_damage(100.0), devourer.base_damage() * 1.2),
		"Soul power did not double the souls' damage")
	devourer.kit.try_swipe()
	_check(is_equal_approx(devourer.kit.get("_cooldowns")[&"swipe"], devourer.kit.swipe_cooldown * 0.5),
		"The swipe's pause did not follow the mutation")
	devourer.kit.try_brand(devourer.global_position + Vector2(100.0, 0.0))
	_check(is_equal_approx(devourer.ability_cooldown_left(&"brand"), devourer.kit.brand_cooldown * 1.5),
		"The brand's cooldown did not follow the mutation")
	_check(is_equal_approx(devourer.kit.dash_velocity().length(),
		devourer.kit.dash_distance * 2.0 / devourer.kit.dash_time), "The dash did not go farther")
	_check(is_equal_approx(devourer.stats.value(&"exodus_rays"), devourer.kit.exodus_max_souls + 10.0),
		"Exodus rays did not grow")
	_hopper(Vector2(300.0, 0.0))
	devourer.set("_since_hit", NelvarSoulDevourer.BURNOUT_DELAY * 0.5 + 0.1)
	_check(devourer.is_burning_out(), "Greed did not hasten the burnout")
	devourer.set("_since_hit", 0.0)
	devourer.health = 50.0
	devourer.absorb_soul(1.0, NelvarSoulDevourer.SOUL_HEAL)
	_check(is_equal_approx(devourer.health, 50.0 + NelvarSoulDevourer.SOUL_HEAL * 2.0),
		"Soul heal did not double (%s)" % devourer.health)
	var souls := devourer.souls
	devourer.take_damage(10.0, Vector2(100.0, 0.0))
	await _wait(0.05)
	_check(is_equal_approx(devourer.souls, souls - 2.0), "A hit knocked out %s souls, not 2" % (souls - devourer.souls))


func _check_melee() -> void:
	var devourer := _devourer()
	await _wait(0.05)
	devourer.souls = 5.0
	var health := devourer.health
	devourer.take_damage(10.0, Vector2(100.0, 0.0))
	_check(is_equal_approx(health - devourer.health, 8.0), "Armor let %s of 10 through, not 8" % (health - devourer.health))
	devourer.set("_invulnerability_left", 0.0)
	devourer.take_damage(10.0, Vector2(100.0, 0.0))
	_check(is_equal_approx(devourer.souls, 4.0), "Two quick hits knocked out %s souls, not 1" % (5.0 - devourer.souls))
	health = devourer.health
	# It walks over to the soul (it may have landed out of the pull's reach).
	await _wait(0.4)
	for soul in _world.get_children().filter(func(node: Node) -> bool: return node is NelvarSoul):
		devourer.global_position = (soul as Node2D).global_position
	await _wait(0.6)
	_check(is_equal_approx(devourer.souls, 5.0) and is_equal_approx(devourer.health - health, NelvarSoulDevourer.SOUL_HEAL),
		"Taking the soul back gave %s souls and %s health" % [devourer.souls, devourer.health - health])

	# A Hopper sitting under it does not hurt.
	var sitting := _hopper(Vector2(0.0, 0.0))
	health = devourer.health
	await _wait(0.3)
	_check(is_equal_approx(devourer.health, health), "A sitting Hopper hurt the Devourer")
	sitting.queue_free()

	# The swipe stuns a foe, then only pushes it till the gap is over.
	devourer = _devourer()
	var foe := _hopper(Vector2(56.0, -24.0))
	foe.set("_squeeze_left", 0.0)
	foe.set("_hold_left", 0.0)
	foe.health = 1000.0
	await _wait(0.05)
	devourer.kit.try_swipe()
	await _wait(0.02)
	_check(foe.is_held(), "The swipe did not stun")
	await _wait(NelvarFlameSwipe.STUN + 0.05)
	_check(not foe.is_held(), "The stun lasted past %s s" % NelvarFlameSwipe.STUN)
	devourer.reset_cooldowns()
	devourer.kit.try_swipe()
	await _wait(0.02)
	_check(not foe.is_held(), "The swipe stunned again within the gap")
	foe.queue_free()

	# A bubble in the swipe flies back, set on fire.
	devourer = _devourer()
	var bubble := (load("res://enemies/whistler/whistler_bubble.tscn") as PackedScene).instantiate() as NelvarWhistlerBubble
	_world.add_child(bubble)
	bubble.launch(Vector2(70.0, 0.0), Vector2.LEFT)
	await _wait(0.03)
	devourer.kit.try_swipe()
	await _wait(0.03)
	_check(is_instance_valid(bubble) and bubble.is_deflected() and bubble.direction.x > 0.0,
		"The swipe did not turn the bubble back")
	if is_instance_valid(bubble):
		bubble.queue_free()
	# Other attacks burst it.
	var other := (load("res://enemies/whistler/whistler_bubble.tscn") as PackedScene).instantiate() as NelvarWhistlerBubble
	_world.add_child(other)
	other.launch(Vector2(-200.0, 0.0), Vector2.LEFT)
	await _wait(0.03)
	devourer.reset_cooldowns()
	devourer.kit.try_brand(Vector2(-200.0, 0.0))
	await _wait(0.7)
	_check(not is_instance_valid(other), "The brand did not burst a bubble")


# Its look (NelvarDevourerAura, the body): a wisp per five souls circling it, its light on
# the ground of its world, flight forward, a hit taken, death; the light goes with it.
func _check_look() -> void:
	var devourer := _devourer()
	await _wait(0.05)
	var aura := devourer.aura
	devourer.souls = 12.0
	await _wait(0.05)
	_check(aura.get("_wisps").size() == 3, "12 souls circle as %d wisps, not 3" % aura.get("_wisps").size())
	devourer.souls = 0.0
	await _wait(0.05)
	_check(aura.get("_wisps").is_empty(), "Wisps circle with no souls")
	var light := _world.get_node_or_null(^"DevourerLight")
	_check(light != null and light.get_index() < devourer.get_index(), "The light is not on the ground under the Devourer")
	var body := devourer.body_visual as NelvarSoulDevourerBody
	body.animate(Vector2.RIGHT, Vector2.RIGHT, false, false)
	_check(String(body.sprite.animation).begins_with("move_"), "Flying forward it plays %s" % body.sprite.animation)
	body.animate(Vector2.LEFT, Vector2.RIGHT, false, false)
	_check(String(body.sprite.animation).begins_with("idle_"), "Backing off it plays %s" % body.sprite.animation)
	devourer.take_damage(5.0, devourer.global_position + Vector2(40.0, 0.0))
	await _wait(0.02)
	_check(body.attack == &"hurt", "A hit taken plays %s, not hurt" % body.attack)
	await _wait(0.4)
	_check(body.attack == &"", "The hit's recoil did not end (%s)" % body.attack)
	devourer.set_health(0.0)
	await _wait(0.05)
	_check(String(body.sprite.animation).begins_with("death_"), "Dying it plays %s" % body.sprite.animation)
	body.animate(Vector2.RIGHT, Vector2.RIGHT, false, false)
	_check(String(body.sprite.animation).begins_with("death_"), "The dead body went back to %s" % body.sprite.animation)
	devourer.free()
	await _wait(0.05)
	_check(not is_instance_valid(light), "The light stayed in the world without the Devourer")
