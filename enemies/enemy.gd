@abstract
class_name NelvarEnemy
extends CharacterBody2D
## What every enemy has: health, a hit (a flash and a cry), knockback, the hold of R
## compression, the Sculptor's roots, the Frostbound's cold, death and the fall into a drop. A concrete enemy (NelvarHopper,
## NelvarRunner, NelvarWhistler) adds only how it moves, attacks and looks, through the
## hooks at the end; it calls super() first in its _ready.
##
## The scene needs $Visual (it flashes when hit), $Shadow and $CollisionShape2D, and is in
## the "enemies" group; $HurtSound is optional. The values that differ from enemy to
## enemy (health, contact damage, death time, knockback) are set in its scene.
##
## The map's hazards find enemies by on_ground(): a map looks for enemies over its drops
## (NelvarGround.fall_at) and calls fall().

## Kills any enemy at once: a fall into a drop (water, lava, a crevasse).
const LETHAL_DAMAGE := 10000.0
## Let out of a web (snare()), it is not caught by one again for this long: time to walk out.
const SNARE_GUARD := 3.0
## The map number from which the late moves open by default (GDD §6.2: maps 3 and 4).
const LATE_FROM := 3
## How often it asks the ground for the way to a crossing (_crossing()), seconds.
const CROSSING_STEP := 0.25
## Set down by a wind current, it slides on with this share of its speed.
const RIDE_KEEP := 0.5
## The longest step of _spring(), seconds. One step a frame is unstable from ~0.09 s on: the
## squash would grow every frame, and the sprite with it, without end.
const SPRING_STEP := 1.0 / 30.0

@export_category("Health")
@export var max_health: float = 40.0
## What touching it does to the player right now, read by the player's hurtbox. Only an
## attack hurts (a Hopper's jump, a Runner's dash): the enemy sets it while it attacks and
## puts it back to 0 — just bumping into an enemy does nothing (GDD §2.1).
@export var contact_damage: float = 0.0
@export var hit_flash_color := Color(2.0, 2.0, 2.0)
@export var hit_flash_duration: float = 0.1
@export var death_duration: float = 0.2
## How much of a kill it counts for (the level, the adaptation meter, the Rejection): one
## of a crowd (an ant) is a share, so crowds do not race the meters.
@export var kill_share: float = 1.0

@export_category("Asleep")
## The first hit on it while it sleeps (_asleep()) passes this many times (before its guard)…
@export var sleeper_scale: float = 2.0
## …and stuns it this long (its own _on_sleeper_hit() does it; 0: no stun).
@export var sleeper_stun: float = 0.0

@export_category("Knockback")
## The share of a push that moves it: a rooted enemy is only rocked.
@export var knockback_scale: float = 1.0
@export var knockback_friction: float = 1800.0

@export_category("Sound")
@export var hurt_stream: AudioStream
## Played on its own (NelvarOneShotSound): the enemy is freed before it ends.
@export var death_stream: AudioStream
## The cry is not repeated sooner than this: a burst of hits is heard as one.
@export var hurt_gap: float = 0.07

## What is underfoot (the spawner gives the map's ground); null — no map (the test
## arena): open ground everywhere.
var ground: NelvarGround
## The map's number in the run, from 1 (the spawner or the map passes it); 0: the player's
## run counts it (NelvarRunState.map_number_of). Late maps open new moves (is_late()), and a
## mini-boss's health grows with it.
var location_number := 0
## The map number from which its late moves open (GDD §6.2).
var late_from := LATE_FROM
var health: float
## Отвергнутое (NelvarEnemyMutations, GDD §3.5): what the cards the player passed over made
## of it. Its attacks hurt damage_scale times as much (hit_damage()); a concrete enemy
## multiplies its walk, dash, jump or shots by pace. Health goes into max_health.
var damage_scale := 1.0
var pace := 1.0
## A tempered one (GDD §6.2): on the later threat steps the spawner sets it before the
## enemy enters the tree, for a kind with a tempered move (NelvarEnemyKind.tempered_move).
## The concrete enemy then has one more move and looks different from half a screen away.
var tempered := false
## A nest's guard (NelvarNest.guards, GDD §3.8): it waits by the nest blind to the player
## (_player_alive() is false, so it stands or idles as it would with no player) until the
## nest wakes it or it is hit. The spawner neither counts it in the crowd and the caps nor
## recycles it while it waits.
var guarding := false
## max_health as the scene sets it, before the cards.
var _base_max_health := 0.0
var _dead := false
## Held still by anything (compression or a web): the longer of the two. The enemies read
## this one; _count_hold() counts both down.
var _hold_left := 0.0
## R compression's part of the hold, and a web's (NelvarSpiderWeb).
var _squeeze_left := 0.0
var _snare_left := 0.0
## The physics frame it was last let out of a web (SNARE_GUARD counts from it).
var _unsnared_frame := -1000000
## Physics time (seconds) till which the Sculptor's roots hold it (apply_root()).
var _rooted_until := -INF
var _knockback_velocity := Vector2.ZERO
## The Frostbound's cold (NelvarChill, GDD §2.5.2): the share of its own speed it keeps. A
## concrete enemy multiplies its walk, dash or jump by it (not the pushes).
var cold_scale := 1.0
## 0..1 while it appears (play_spawn_animation): the look scales with it.
var _appear := 1.0
var _last_hurt_sound := -INF
var _flash_tween: Tween
## The player (the "player" group; _seek_player() finds it again after a restart).
var _player: Node2D
## The look's springy squash (scale + _pulse) and how fast it moves; _kick() jolts it.
var _pulse := Vector2.ZERO
var _pulse_velocity := Vector2.ZERO
## The first hit on it asleep has been taken (×sleeper_scale): only once.
var _sleeper_hit := false
## Blinking (_blinking()): time left with the eyes shut, and till the next blink.
var _blink_left := 0.0
var _next_blink := 0.0
## In a wind current of the islands (ride()): it carries it while the map asks every step.
var _riding := false
var _ride_asked := false
var _ride_flow := Vector2.ZERO
var _ride_time := 0.0
## The brinks stopped it before the current took it.
var _ride_edges := false
## NelvarGround.crossing() as last asked, and till it is asked again.
var _crossing_to := Vector2.INF
var _crossing_left := randf() * CROSSING_STEP

## on_ground() of this frame and what it was built from.
static var _ground_cache: Array[NelvarEnemy] = []
static var _ground_frame := Vector2i(-1, -1)
static var _ground_group_count := -1

@onready var visual: Node2D = $Visual
@onready var shadow: Node2D = $Shadow
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var hurt_sound: AudioStreamPlayer2D = get_node_or_null(^"HurtSound")


func _ready() -> void:
	_base_max_health = max_health
	health = max_health
	_take_mutations()
	if hurt_sound != null:
		hurt_sound.stream = hurt_stream


## Asks its art for every look it may take (NelvarEnemyArt.looks_of(): they are painted ahead
## on a thread, NelvarArtWarmer), the commonest first. Only a kind whose looks take a
## millisecond or more each does it. Called on one out of the tree, before its _ready().
func ask_looks() -> void:
	pass


## The living enemies on the ground, where the map's hazards reach them (not in the air).
## A map asks several times a frame, so the list is built once a frame and shared (read
## only): it is built again when one of it has died, left the ground or gone, or the
## group has changed. One that lands is seen the next frame.
static func on_ground(tree: SceneTree) -> Array[NelvarEnemy]:
	var frame := Vector2i(Engine.get_physics_frames(), Engine.get_process_frames())
	var count := tree.get_node_count_in_group(&"enemies")
	if frame == _ground_frame and count == _ground_group_count and _ground_still():
		return _ground_cache
	var found: Array[NelvarEnemy] = []
	for node in tree.get_nodes_in_group(&"enemies"):
		var enemy := node as NelvarEnemy
		if enemy != null and not enemy.is_dead() and not enemy.is_airborne():
			found.append(enemy)
	found.make_read_only()
	_ground_cache = found
	_ground_frame = frame
	_ground_group_count = count
	return found


static func _ground_still() -> bool:
	for item: Variant in _ground_cache as Array:
		if not is_instance_valid(item):
			return false
		var enemy: NelvarEnemy = item
		if enemy.is_dead() or enemy.is_airborne():
			return false
	return true


# --- public: what attacks, hazards and the spawner call -----------------------

## What its attack does to the player now: contact_damage, made stronger or weaker by
## the cards it got (the player's hurtbox reads it).
func hit_damage() -> float:
	return contact_damage * damage_scale


## Отвергнутое: takes `factors` ({health, damage, speed}, NelvarMutationDirector.
## enemy_factors()); a wounded one keeps the share of health it had.
func apply_mutations(factors: Dictionary) -> void:
	if _dead:
		return
	var share := health / max_health if max_health > 0.0 else 1.0
	max_health = _base_max_health * float(factors.get(&"health", 1.0))
	health = max_health * share
	damage_scale = float(factors.get(&"damage", 1.0))
	pace = float(factors.get(&"speed", 1.0))


## `from`: where the hit came from (a shot's last point, the player who cast a wave);
## INF — from every side (a fall, compression), which no guard turns aside. An enemy
## with a guard of its own (the Shield Bearer's shield) takes the hit in _absorb. The first
## hit on it asleep (_asleep()) passes ×sleeper_scale, before the guard.
func take_damage(amount: float, from: Vector2 = Vector2.INF) -> void:
	if _dead:
		return
	if amount > 0.0:
		guarding = false
	var woken := false
	if not _sleeper_hit and amount > 0.0 and _asleep():
		_sleeper_hit = true
		woken = true
		amount *= sleeper_scale
	amount = _absorb(amount, from)
	if amount <= 0.0:
		return
	health -= amount
	_flash()
	if woken:
		_on_sleeper_hit()
	_on_hurt()
	_play_hurt_sound()
	if health <= 0.0:
		_die()


## A pointed hit (the player's wind shot) flying along `direction`, from `from`: an enemy
## that cares where the line goes answers it itself; any other takes it as take_damage().
func take_shot(amount: float, from: Vector2, _direction: Vector2) -> void:
	take_damage(amount, from)


## Killed at once, past every guard (_absorb: the Sky Jelly up on its gas, a Cloud Ray under
## the clouds), as by a hit: the reward and all. For the console.
func slay() -> void:
	if _dead:
		return
	health = 0.0
	_flash()
	_on_hurt()
	_play_hurt_sound()
	_die()


## Into a drop the map has found under it.
func fall() -> void:
	take_damage(LETHAL_DAMAGE)


## Compression holds it against a push; a push tears it out of a web.
func apply_knockback(force: Vector2) -> void:
	if _dead or _squeeze_left > 0.0 or is_rooted():
		return
	if _snare_left > 0.0:
		free_snare()
	_knockback_velocity += force * knockback_scale
	_on_knockback()


## R compression: held still for `duration` (a longer hold wins), the push it had is lost.
func apply_hold(duration: float) -> void:
	if _dead or duration <= 0.0:
		return
	_on_hold()
	_knockback_velocity = Vector2.ZERO
	_squeeze_left = maxf(_squeeze_left, duration)
	_hold_left = maxf(_squeeze_left, _snare_left)


## Caught in a web for `duration` (a longer one wins): held still like compression, and it
## breaks off what it was doing. Not again within SNARE_GUARD of being let out.
func snare(duration: float) -> void:
	if _dead or duration <= 0.0 or not can_be_snared():
		return
	if _snare_left <= 0.0:
		_on_hold()
		_knockback_velocity = Vector2.ZERO
	_snare_left = maxf(_snare_left, duration)
	_hold_left = maxf(_squeeze_left, _snare_left)


## The web is torn (or it was pushed out): let go at once.
func free_snare() -> void:
	if _snare_left <= 0.0:
		return
	_snare_left = 0.0
	_hold_left = _squeeze_left
	_unsnared_frame = Engine.get_physics_frames()


func is_snared() -> bool:
	return _snare_left > 0.0


## Not in a web and not just let out of one.
func can_be_snared() -> bool:
	if _dead or _snare_left > 0.0:
		return false
	var guard := ceili(SNARE_GUARD * Engine.physics_ticks_per_second)
	return Engine.get_physics_frames() - _unsnared_frame >= guard


## The Sculptor's roots (NelvarRootRow): for `duration` seconds it cannot move — no
## walking, no attack that carries it (a Runner's dash, a Hopper's jump) and no push — but
## it still attacks from where it stands. A longer hold wins; the row renews it every frame.
func apply_root(duration: float) -> void:
	if _dead or duration <= 0.0:
		return
	var caught := not is_rooted()
	_rooted_until = maxf(_rooted_until, _physics_now() + duration)
	_knockback_velocity = Vector2.ZERO
	if caught:
		_on_root()


func is_rooted() -> bool:
	return not _dead and _physics_now() < _rooted_until


## The hold ends now (the Frostbound shatters the ice it was frozen in): the compression's
## hold (apply_hold); a web holds on.
func release_hold() -> void:
	if _squeeze_left > 0.0:
		_squeeze_left = minf(_squeeze_left, 0.001)
		_hold_left = maxf(_squeeze_left, _snare_left)


func play_spawn_animation(duration: float) -> void:
	if _dead or duration <= 0.0:
		return
	_appear_over(duration)


func is_dead() -> bool:
	return _dead


## Held by R compression (a web does not count).
func is_held() -> bool:
	return _squeeze_left > 0.0


## Off the ground (a hopper mid-jump, one in a wind current): the hazards on it do not
## reach it.
func is_airborne() -> bool:
	return _riding and not _dead


## A wind current of the islands can carry it (NelvarWindCurrent): the ones that go on foot
## and call _update_ride() say yes.
func can_ride() -> bool:
	return false


## It would step into a current's mouth now, on its way to the player (a concrete enemy adds:
## not in the middle of an attack).
func wants_ride() -> bool:
	return can_ride() and not _riding and _hold_left <= 0.0 and not is_rooted() and _player_alive()


## Carried by a wind current this physics step at `flow` (world units a second): the map asks
## every step the current holds it, before it moves. Meanwhile it is airborne and does nothing
## of its own, the brinks do not stop it, and a push can throw it out: over the sky it falls.
func ride(flow: Vector2) -> void:
	_ride_flow = flow
	_ride_asked = true
	if _riding or _dead:
		return
	_ride_time = 0.0
	_ride_edges = collision_mask & NelvarGround.EDGE_LAYER != 0
	_on_ride()
	_riding = true
	collision_mask &= ~NelvarGround.EDGE_LAYER


## True while a wind current carries it.
func is_riding() -> bool:
	return _riding and not _dead


## How wide a track it rolls in the snow under it (NelvarSnowMarks): the radius of a
## rolling ball, world units; 0 leaves none.
func roll_track() -> float:
	return 0.0


## High overhead (the Sky Jelly up on its gas): blows at arm's length (the Soul Devourer's
## Flame Swipe, its burning trail) do not reach it; shots, waves and compression do.
func is_overhead() -> bool:
	return false


## Out of reach (a Fire Shark under the lava): it is off the Enemies layer, and
## compression neither picks it nor goes on squeezing it.
func is_hidden() -> bool:
	return false


## R compression may pick it and go on squeezing it: out of reach it may not (a Cloud
## Ray is caught only on its pass along the edge).
func can_be_held() -> bool:
	return not is_hidden()


## The map's number in the run, from 1: as the spawner or the map set it, else the
## player's run's visits (1 outside a run).
func map_number() -> int:
	if location_number > 0:
		return location_number
	_seek_player()
	return NelvarRunState.map_number_of(_player)


## On a late map (map_number() from late_from on): the moves of the late maps are open.
func is_late() -> bool:
	return map_number() >= late_from


## How many of the spawner's enemies it stands for (NelvarEnemySpawner counts these, not
## nodes): a Snowball clump made of three is three.
func head_count() -> int:
	return 1


## Came at one spot with `group` (itself first; NelvarEnemyKind.group, or several from the
## console): a kind that keeps together makes its band of them here.
func gather(_group: Array[NelvarEnemy]) -> void:
	pass


# --- for the enemies ------------------------------------------------------------

## The push dies down; `grip` under 1 (ice) lets it slide on longer.
func _settle_knockback(delta: float, grip: float = 1.0) -> void:
	_knockback_velocity = _knockback_velocity.move_toward(
		Vector2.ZERO, knockback_friction * grip * delta)


## Counts the hold down (compression and a web), keeping it still; true on the frame it
## lets go.
func _count_hold(delta: float) -> bool:
	_squeeze_left = maxf(_squeeze_left - delta, 0.0)
	if _snare_left > 0.0:
		_snare_left -= delta
		if _snare_left <= 0.0:
			_snare_left = 0.0
			_unsnared_frame = Engine.get_physics_frames()
	_hold_left = maxf(_squeeze_left, _snare_left)
	_knockback_velocity = Vector2.ZERO
	return _hold_left <= 0.0


## First in the _physics_process of one that can_ride(): moves it along the current and is
## true while that is all it does. Held (compression) it is not moved: its own hold runs.
func _update_ride(delta: float) -> bool:
	if not _riding:
		return false
	if not _ride_asked:
		# Set down, or thrown out of it.
		_riding = false
		_crossing_left = 0.0
		if _ride_edges:
			collision_mask |= NelvarGround.EDGE_LAYER
		_knockback_velocity += _ride_flow * RIDE_KEEP
		return false
	_ride_asked = false
	_ride_time += delta
	if _hold_left > 0.0:
		return false
	velocity = _ride_flow + _knockback_velocity
	move_and_slide()
	_settle_knockback(delta)
	return true


## How high it hangs over a current, bobbing (art px); 0 on the ground.
func _ride_height() -> float:
	return 2.0 + sin(_ride_time * 5.0) * 0.8 if is_riding() else 0.0


## Where to go to get over to the player by a crossing (NelvarGround.crossing(), asked every
## CROSSING_STEP); INF when there is none to make for.
func _crossing(delta: float) -> Vector2:
	_crossing_left -= delta
	if _crossing_left <= 0.0:
		_crossing_left = CROSSING_STEP
		_crossing_to = ground.crossing(global_position) if ground != null else Vector2.INF
	return _crossing_to


## Seconds of physics time: the roots' clock stands still on pause.
static func _physics_now() -> float:
	return float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second


## Takes the cards the enemies got so far (Отвергнутое) from the player's mutations; the
## director hands the later ones to every living enemy itself.
func _take_mutations() -> void:
	_seek_player()
	if _player == null:
		return
	var director := _player.get_node_or_null(^"Mutations") as NelvarMutationDirector
	if director != null:
		apply_mutations(director.enemy_factors())


## Finds the player when it has none (or it is gone).
func _seek_player() -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group(&"player") as Node2D


## The player is there and alive (a stand-in without is_dead() counts as alive), and it
## is no guard still waiting (guarding).
func _player_alive() -> bool:
	if guarding or not is_instance_valid(_player):
		return false
	return not (_player.has_method("is_dead") and _player.call("is_dead"))


## A jolt to the springy squash of the look.
func _kick(amount: Vector2) -> void:
	_pulse += amount


## The squash springs back (`stiffness`, `damping`); a long frame goes in steps of SPRING_STEP
## at most.
func _spring(delta: float, stiffness: float, damping: float) -> void:
	var steps := maxi(1, ceili(delta / SPRING_STEP))
	var step := delta / steps
	for i in steps:
		_pulse_velocity += (-stiffness * _pulse - damping * _pulse_velocity) * step
		_pulse += _pulse_velocity * step


## True while the eyes are shut in a blink of `length` seconds, now and then.
func _blinking(delta: float, length: float) -> bool:
	if _blink_left > 0.0:
		_blink_left -= delta
		return true
	_next_blink -= delta
	if _next_blink <= 0.0:
		_next_blink = randf_range(2.0, 5.0)
		_blink_left = length
	return false


## A sound that is playing dies away over `time` and stops.
func _fade_out(sound: AudioStreamPlayer2D, time: float) -> void:
	if not sound.playing:
		return
	var tween := create_tween()
	tween.tween_property(sound, "volume_db", -40.0, time)
	tween.tween_callback(sound.stop)


## Caught by the Sculptor's roots: break off what would carry it away (a dash, a jump).
func _on_root() -> void:
	pass


## Dying: hands `effect` (a child: dust, air let out) to the parent, so it plays on after
## the enemy is freed. False when there is nothing to hand over or nowhere to.
func _leave_behind(effect: Node) -> bool:
	var parent := get_parent()
	if not is_instance_valid(effect) or parent == null:
		return false
	remove_child(effect)
	parent.add_child(effect)
	return true


func _flash() -> void:
	if _flash_tween != null:
		_flash_tween.kill()
	visual.modulate = hit_flash_color
	_flash_tween = create_tween()
	_flash_tween.tween_property(visual, "modulate", Color.WHITE, hit_flash_duration)


func _play_hurt_sound() -> void:
	if hurt_sound == null or hurt_sound.stream == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_hurt_sound >= hurt_gap:
		_last_hurt_sound = now
		hurt_sound.play()


func _die() -> void:
	_dead = true
	_break_off()
	remove_from_group(&"enemies")
	_count_kill()
	# take_damage comes from a physics signal: the collider is turned off deferred.
	collision_shape.set_deferred("disabled", true)
	_knockback_velocity = Vector2.ZERO
	velocity = Vector2.ZERO
	NelvarOneShotSound.play(get_parent(), death_stream, global_position, -1.0, 1.0, 0.0)
	_on_death()


# --- hooks: what a concrete enemy adds ------------------------------------------

## The kill goes to the player (the "player" group): kill_share of one, toward the level,
## the adaptation meter and the Rejection. A mini-boss gives its reward its own way.
func _count_kill() -> void:
	get_tree().call_group(&"player", &"register_kill", kill_share)


## Hit and still alive or not: a jolt of its own (the flash and the cry are done).
func _on_hurt() -> void:
	pass


## Asleep (a mini-boss in its lair, a Mushroom passing for a puffball): the first hit on it
## passes ×sleeper_scale.
func _asleep() -> bool:
	return false


## The first hit on it asleep landed (before _on_hurt): a stun of its own (sleeper_stun).
func _on_sleeper_hit() -> void:
	pass


## A hit of `amount` from `from` (INF: every side): how much of it reaches the health.
## A guard takes the rest itself (and shows it); 0 — no flash, no cry.
func _absorb(amount: float, _from: Vector2) -> float:
	return amount


## Pushed (the push is already added to _knockback_velocity).
func _on_knockback() -> void:
	pass


## Caught by R compression: break off what it was doing.
func _on_hold() -> void:
	pass


## Taken by a wind current (ride()): break off what it was doing.
func _on_ride() -> void:
	pass


## Dying, before it is counted as killed: stop what it was doing (a dash, a breath).
func _break_off() -> void:
	pass


## Grows into the world over `duration`.
func _appear_over(duration: float) -> void:
	_appear = 0.0
	create_tween().tween_property(self, "_appear", 1.0, duration) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Dead (out of the group, the collider off, the push gone): its own end, which frees it.
@abstract func _on_death() -> void
