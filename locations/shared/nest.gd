class_name NelvarNest
extends Area2D
## Гнездо (GDD §3.8): the place one kind of the map's enemies comes from. While it is whole
## and the Wanderer is near it, its kind comes more often and more of it may be alive
## (NelvarEnemySpawner.add_nest()); broken, its kind comes half as often to the end of the
## map, and the breaking counts as REWARD_KILLS kills for the level and the adaptation (the
## Devourer's souls with them), never for the Rejection.
##
## This node is what the attacks hit: an area on the Enemies layer (the player's shots and
## waves are areas, and they do not notice static bodies), a circle of `radius` at the foot
## and `hit_rect` over the look, so a shot at what is drawn lands. The player's shots, waves
## and blows find it as they find an enemy and call take_damage(). Beside it a low solid body
## of `radius` (the flight and the dash pass over it) keeps walkers out. It is no enemy: not
## in the "enemies" group, so the spawner does not count it, touching it is safe and R
## compression does not take it.
##
## It defends itself: the first hit and each third of its health lost let out a few of its
## kind (`release`), after SWELL_TIME of the nest swelling and stirring (the look shakes,
## a dry rising stir is heard). The look (`look`, the map's own, a child of this node) is
## told set_wound(share lost) and set_broken() if it has them; this node swells, shakes and
## flashes it.
##
## It is guarded: when the Wanderer comes near, a few of its kind already stand round it
## (`guard`, NelvarEnemySpawner.call_guards()), blind to them (NelvarEnemy.guarding) until
## they come within GUARD_NOTICE of the nest or of a guard, or a guard or the nest is hit:
## then all of them wake at once.

signal broke
signal let_out(count: int)

## Seconds the nest swells before its kind comes out.
const SWELL_TIME := 1.0
## Releases: the first hit and each third of the health lost.
const THIRDS := 3
## What breaking it counts for (kills: the level, the adaptation, the Devourer's souls).
const REWARD_KILLS := 5.0
## The defenders come out this far beyond the body, away from the Wanderer.
const RELEASE_OUT := 34.0
## Its guards wake when the Wanderer is this near the nest or one of them.
const GUARD_NOTICE := 460.0
const HUM := preload("res://assets/audio/sfx/nest_hum.wav")
const SWELL := preload("res://assets/audio/sfx/nest_swell.wav")
const BREAK := preload("res://assets/audio/sfx/nest_break.wav")
const HUM_VOLUME := -14.0
const HUM_REACH := 1000.0

## The body's radius (world units): the solid foot, hit as well.
@export var radius := 40.0
## What the attacks hit over the look as well (local; no size: the foot alone).
@export var hit_rect := Rect2()
## Health at threat step 1 (about six Hoppers'); the spawner's step raises it as it raises
## the enemies' (NelvarThreat.health()).
@export var base_health := 450.0
## How many of its kind come out at a time.
@export var release := Vector2i(2, 3)
## How many of its kind wait round it (guards).
@export var guard := 3
## The hum's pitch (each kind's nest sounds its own).
@export var hum_pitch := 1.0

## The spawner's kind it breeds (its scene is what is matched).
var kind: NelvarEnemyKind
## The map's look: set_wound(lost: float), set_broken() if it has them.
var look: Node2D
## Brings its kind and lets out its defenders (null: none, as in some tests).
var spawner: NelvarEnemySpawner
## The kind's cry when the nest is hit (its own hurt sound).
var hurt_stream: AudioStream
## A preview's (NelvarVisit.preview): silent until release().
var held := false
var broken := false
## Its guards still waiting (NelvarEnemy.guarding), and whether they have come (once).
var guards: Array[NelvarEnemy] = []
var guarded := false
var health := 0.0
var max_health := 0.0

## Releases asked for so far (the first hit, then each third lost) and let out.
var _asked := 0
var _done := 0
## Seconds left of the swell before the next release; < 0: not swelling.
var _swell_left := -1.0
var _pulse := 0.0
## Where the look stands when still (the swell shakes it round there); INF until it first swells.
var _look_home := Vector2.INF
var _hum: AudioStreamPlayer2D
var _flash_tween: Tween
var _last_hurt := -INF
var _solid: StaticBody2D


func _ready() -> void:
	collision_layer = NelvarEnemyHurtbox.LAYER
	collision_mask = 0
	monitoring = false
	var circle := CircleShape2D.new()
	circle.radius = radius
	_add_shape(self, circle, Vector2.ZERO)
	if hit_rect.has_area():
		var rect := RectangleShape2D.new()
		rect.size = hit_rect.size
		_add_shape(self, rect, hit_rect.get_center())
	_solid = StaticBody2D.new()
	_solid.collision_layer = NelvarObstacle.LOW_OBSTACLE_LAYER
	_solid.collision_mask = 0
	_add_shape(_solid, circle, Vector2.ZERO)
	add_child(_solid)
	if max_health <= 0.0:
		max_health = base_health
		health = max_health
	var loop := HUM.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	_hum = AudioStreamPlayer2D.new()
	_hum.stream = loop
	_hum.bus = &"SFX"
	_hum.volume_db = HUM_VOLUME
	_hum.pitch_scale = hum_pitch
	_hum.max_distance = HUM_REACH
	_hum.attenuation = 1.6
	add_child(_hum)
	if spawner != null:
		spawner.add_nest(self)
	if not broken and not held:
		_hum.play()


static func _add_shape(body: CollisionObject2D, shape: Shape2D, at: Vector2) -> void:
	var node := CollisionShape2D.new()
	node.shape = shape
	node.position = at
	body.add_child(node)


## The preview became the map played: the nest is heard.
func release_preview() -> void:
	if not held:
		return
	held = false
	if not broken and is_inside_tree():
		_hum.play()


## Its kind's scene path ("" when it has none).
func breeds() -> String:
	return kind.scene.resource_path if kind != null and kind.scene != null else ""


func is_dead() -> bool:
	return broken


## Health left as a share of the whole.
func health_share() -> float:
	return clampf(health / maxf(max_health, 0.001), 0.0, 1.0)


## Swelling: its kind comes out within SWELL_TIME.
func swelling() -> bool:
	return _swell_left >= 0.0


## Any attack of the player. The first hit sets the health by the spawner's threat step
## (it may change between the preview and the map played).
func take_damage(amount: float, _from: Vector2 = Vector2.INF) -> void:
	if broken or held or amount <= 0.0:
		return
	if _asked == 0:
		_scale_health()
	wake_guards()
	health -= amount
	_flash()
	_cry()
	if health <= 0.0:
		_break()
		return
	var lost := 1.0 - health_share()
	# The first hit, then one more at each third lost (the last third breaks it).
	var due := mini(1 + floori(lost * THIRDS + 0.0001), THIRDS)
	if due > _asked:
		_asked = due
		if not swelling():
			_swell_left = SWELL_TIME
			NelvarOneShotSound.play(get_parent(), SWELL, global_position, -2.0, hum_pitch, 0.0)
	if look != null and look.has_method(&"set_wound"):
		look.call(&"set_wound", lost)


func _scale_health() -> void:
	var step := spawner.threat if spawner != null and is_instance_valid(spawner) else 0
	var whole := base_health * (NelvarThreat.health(step) if step > 0 else 1.0)
	if not is_equal_approx(whole, max_health):
		health = whole * health_share()
		max_health = whole


func _physics_process(delta: float) -> void:
	if not guards.is_empty():
		_watch_guards()
	_pulse = fmod(_pulse + delta, TAU * 8.0)
	if broken or not swelling():
		_settle_look()
		return
	_swell_left -= delta
	var grown := 1.0 - maxf(_swell_left, 0.0) / SWELL_TIME
	if look != null:
		if not _look_home.is_finite():
			_look_home = look.position
		# Swells, quicker and wider toward the end, and stirs.
		var beat := sin(_pulse * (14.0 + 16.0 * grown))
		look.scale = Vector2(1.0 + 0.1 * grown + 0.04 * beat, 1.0 + 0.14 * grown - 0.04 * beat)
		look.position = _look_home + Vector2(roundf(randf_range(-1.0, 1.0) * grown * 2.0), 0.0)
	if _swell_left > 0.0:
		return
	_let_out()
	_swell_left = SWELL_TIME if _done < _asked else -1.0


## The guards still waiting wake: they go for the Wanderer as any of their kind.
func wake_guards() -> void:
	for enemy in guards:
		if is_instance_valid(enemy):
			enemy.guarding = false
	guards.clear()


## All the guards wake when one of them was hit (it woke itself) or the Wanderer came
## within GUARD_NOTICE of the nest or of one of them.
func _watch_guards() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var reach := GUARD_NOTICE * GUARD_NOTICE
	var near := player != null and player.global_position.distance_squared_to(global_position) <= reach
	for enemy in guards:
		if near:
			break
		if not is_instance_valid(enemy) or enemy.is_dead() or not enemy.guarding:
			near = true
		elif player != null and player.global_position.distance_squared_to(enemy.global_position) <= reach:
			near = true
	if near:
		wake_guards()


func _settle_look() -> void:
	if look != null and look.scale != Vector2.ONE:
		look.scale = look.scale.lerp(Vector2.ONE, 0.3)
		look.position = _look_home
		if look.scale.distance_to(Vector2.ONE) < 0.01:
			look.scale = Vector2.ONE


## A few of its kind come out beside it, on the side away from the Wanderer (else to a side,
## where there is ground: not into a trunk).
func _let_out() -> void:
	_done += 1
	if spawner == null or not is_instance_valid(spawner):
		return
	var away := Vector2.DOWN
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null and player.global_position != global_position:
		away = player.global_position.direction_to(global_position)
	var count := randi_range(release.x, maxi(release.x, release.y))
	for turn: float in [0.0, PI * 0.5, -PI * 0.5, PI]:
		var came := spawner.spawn_from_nest(self, global_position + away.rotated(turn) * (radius + RELEASE_OUT), count)
		if not came.is_empty():
			let_out.emit(came.size())
			return


## Broken: the reward, its kind calms down, the look falls apart and the body is gone.
func _break() -> void:
	broken = true
	health = 0.0
	_swell_left = -1.0
	set_deferred(&"collision_layer", 0)
	_solid.set_deferred(&"collision_layer", 0)
	_hum.stop()
	NelvarOneShotSound.play(get_parent(), BREAK, global_position, 0.0, hum_pitch, 0.0)
	NelvarPixelBurst.spawn(get_parent(), global_position, Color(0.42, 0.3, 0.18), 22, Vector2(80.0, 200.0))
	get_tree().call_group(&"player", &"register_kill", REWARD_KILLS, false)
	if look != null:
		look.scale = Vector2.ONE
		if _look_home.is_finite():
			look.position = _look_home
		if look.has_method(&"set_broken"):
			look.call(&"set_broken")
	broke.emit()


func _flash() -> void:
	if look == null:
		return
	if _flash_tween != null:
		_flash_tween.kill()
	look.modulate = Color(2.0, 2.0, 2.0)
	_flash_tween = create_tween()
	_flash_tween.tween_property(look, "modulate", Color.WHITE, 0.1)


func _cry() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if hurt_stream == null or now - _last_hurt < 0.07:
		return
	_last_hurt = now
	NelvarOneShotSound.play(get_parent(), hurt_stream, global_position, -3.0, 0.8, 0.0)
