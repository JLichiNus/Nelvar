class_name NelvarIcicle
extends Area2D
## An icicle thrown by a Snowball (NelvarSnowball). It flies low and straight to where the
## player was when the aim locked; the node is its narrow shadow on the floor (the icicle
## is a little above it), on the Enemies layer like a Whistler's bubble.
##
## - It hurts a player on the ground and breaks; a player in flight it passes by.
## - A wall or a column breaks it; brinks do not: over a crevasse it flies on to the end
##   of its way and drops.
## - The LMB shot breaks it (take_damage).
## - The RMB wave turns it (deflect): it flies the wave's way faster, in the colours of the
##   player's wind, and hurts the first enemy it meets instead of the player.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_PLAYER_ATTACKS := 4
const LAYER_ENEMIES := 8
## How high over its shadow it flies.
const HEIGHT := 10.0
const RADIUS := 5.0

var speed := 380.0
var max_distance := 420.0
var damage := 5.0
var deflected_damage := 15.0
var deflected_speed_scale := 1.8
var pixel_size := 3
var direction := Vector2.RIGHT
var shadow_color := Color(0.0, 0.0, 0.0, 0.25)
var break_stream: AudioStream
## The thrower's icicle colours [shade, body, light, outline], and the wind's.
var colors: Array[Color] = [Color("2f8fb4"), Color("6fd2ea"), Color("dcfbff"), Color("0e3346")]
var wind_colors: Array[Color] = [Color("5d9fc2"), Color("9fd3ea"), Color("eefaff"), Color("2c4a6b")]

var _from := Vector2.ZERO
var _deflected := false
var _broken := false
var _travelled := 0.0
var _index := -1
var _sprite: Sprite2D
var _shadow: Sprite2D
var _dust: NelvarRunnerDust


## Its numbers and colours from the Snowball that throws it.
func setup(snowball: NelvarSnowball) -> void:
	speed = snowball.icicle_speed
	max_distance = snowball.icicle_range
	damage = snowball.icicle_damage
	deflected_damage = snowball.deflected_damage
	deflected_speed_scale = snowball.deflected_speed_scale
	pixel_size = snowball.pixel_size
	shadow_color = snowball.shadow_color
	break_stream = snowball.icicle_break_stream
	colors = [snowball.icicle_shade, snowball.icicle_color, snowball.icicle_light, snowball.icicle_outline]


func _init() -> void:
	collision_layer = LAYER_ENEMIES
	collision_mask = LAYER_WORLD | LAYER_PLAYER
	monitoring = true
	monitorable = true
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)


func _ready() -> void:
	_shadow = Sprite2D.new()
	_shadow.scale = Vector2.ONE * pixel_size
	_shadow.texture = NelvarSnowballArt.icicle_shadow(self)
	add_child(_shadow)
	_sprite = Sprite2D.new()
	_sprite.scale = Vector2.ONE * pixel_size
	_sprite.position = Vector2(0.0, -HEIGHT)
	add_child(_sprite)
	_dust = NelvarRunnerDust.new()
	add_child(_dust)
	body_entered.connect(_on_body_entered)
	_update_sprite()


func launch(from: Vector2, way: Vector2) -> void:
	global_position = from
	_from = from
	if way.length_squared() > 0.0001:
		direction = way.normalized()
	_update_sprite()


## [shade, body, light, outline]: its own, or the wind's once turned back.
func palette(wind: bool) -> Array[Color]:
	return wind_colors if wind else colors


func is_deflected() -> bool:
	return _deflected


func is_broken() -> bool:
	return _broken


func _physics_process(delta: float) -> void:
	if _broken:
		return
	var step := direction * speed * delta
	global_position += step
	_travelled += step.length()
	if _travelled >= max_distance:
		_drop()
		return
	if not _deflected:
		_check_player()


# Polled every frame: a player who lands inside it is hit too.
func _check_player() -> void:
	for body in get_overlapping_bodies():
		var player := body as NelvarPlayer
		if player == null or player.is_dead() or player.is_flight_protected() or player.is_falling():
			continue
		player.take_damage(damage, _from)
		_shatter(true)
		return


## The LMB shot breaks it (a turned one is off the Enemies layer).
func take_damage(_amount: float, _from_point: Vector2 = Vector2.INF) -> void:
	if not _deflected:
		_shatter(true)


## The RMB wave (or the Devourer's swipe) turns it the wave's way.
func deflect(wave_direction: Vector2, _style := &"wind") -> void:
	if _broken or _deflected:
		return
	_deflected = true
	direction = wave_direction.normalized()
	speed *= deflected_speed_scale
	_travelled = 0.0
	# Called from a physics signal: layers only deferred.
	set_deferred("collision_layer", LAYER_PLAYER_ATTACKS)
	set_deferred("collision_mask", LAYER_WORLD | LAYER_ENEMIES)
	_update_sprite()


func _on_body_entered(body: Node) -> void:
	if _broken:
		return
	var other := body as CollisionObject2D
	if other == null:
		return
	if other.collision_layer & LAYER_ENEMIES != 0:
		if _deflected and body.has_method("take_damage"):
			body.call("take_damage", deflected_damage, global_position - direction * 12.0)
			_shatter(true)
		return
	if other.collision_layer & LAYER_WORLD != 0 and other.collision_layer & NelvarGround.EDGE_LAYER == 0:
		_shatter(true)


## Into splinters where it is.
func _shatter(loud: bool) -> void:
	if _broken:
		return
	_broken = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	var tint := palette(_deflected)
	var at := global_position + Vector2(0.0, -HEIGHT)
	for i in 6:
		var out := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + out * 2.0, out * randf_range(40.0, 110.0) - direction * 30.0,
			tint[i % 3], randf_range(0.25, 0.45), 1, -80.0)
	if loud:
		NelvarOneShotSound.play(get_parent(), break_stream, global_position, -6.0, randf_range(0.95, 1.1), 0.0)
	_sprite.visible = false
	_shadow.visible = false
	_finish()


## At the end of its way it falls to the floor (or down a crevasse) and is gone.
func _drop() -> void:
	_broken = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_sprite, "position:y", 0.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(self, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(queue_free)


func _finish() -> void:
	if _dust.get_parent() == self and get_parent() != null:
		remove_child(_dust)
		get_parent().add_child(_dust)
		_dust.release()
	queue_free()


func _update_sprite() -> void:
	if _sprite == null:
		return
	var index := posmod(roundi(direction.angle() / (TAU / NelvarSnowballArt.ICICLE_DIRECTIONS)),
		NelvarSnowballArt.ICICLE_DIRECTIONS)
	if index == _index and _sprite.texture != null and not _deflected:
		return
	_index = index
	_sprite.texture = NelvarSnowballArt.icicle(self, index, _deflected)
