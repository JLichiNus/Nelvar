class_name NelvarCloudBolt
extends Area2D
## A clot of cloud shot by the Cloud Ray (NelvarCloudRay): a dense white ball with a blue
## rim and a dark outline, a tail of small puffs behind it. It flies straight at the
## height it was shot from; the collider is its point on the islands' plane (like the
## Whistler's bubble), and a small shadow under it shows where that is.
##
## - On a player who is not protected by flight it bursts and hurts.
## - A trunk or a rock bursts it; shores and bridge sides do not (it flies out over the
##   clouds and fades at the end of its way).
## - The LMB shot bursts it (take_damage, like an enemy on the Enemies layer).
## - The RMB wave bats it back (deflect): it flies on the way the wave goes, as fast, on
##   the player's attacks layer, and hurts the enemies it meets, a ray over the clouds
##   too (under them a ray is off every layer).
## - A lead clot (the last of a late volley, `lead`) has a dark core, and a cross on the
##   ground marks where it was aimed (mark_at) until it is past it.

const LAYER_WORLD := 1
const LAYER_PLAYER := 2
const LAYER_PLAYER_ATTACKS := 4
const LAYER_ENEMIES := 8
## A puff of the tail is left this often.
const TAIL_GAP := 0.045

@export_category("Flight")
@export var speed: float = 230.0
@export var max_distance: float = 720.0
@export var damage: float = 8.0
@export var deflected_damage: float = 15.0
@export var float_height: float = 24.0
@export var grow_duration: float = 0.12

@export_category("Visual")
## Collider radius; the drawn ball is about as big (6 texels across).
@export var radius: float = 8.0
@export_range(1, 8, 1) var pixel_size: int = 3
@export var core_color := Color("ffffff")
@export var rim_color := Color("a9d4f5")
@export var outline_color := Color("5b78a8")
@export var tail_color := Color("e6f0fb")
## The deflected clot takes the colours of the player's wind.
@export var wind_rim := Color("9fd3ea")
@export var wind_outline := Color("2c4a6b")
@export var shadow_color := Color(0.12, 0.2, 0.42, 0.25)
## A lead clot's core and its cross on the ground.
@export var lead_core := Color("3a5688")
@export var mark_color := Color(0.85, 0.95, 1.0, 0.95)
@export var mark_dark := Color(0.16, 0.25, 0.48, 0.6)

@export_category("Sound")
@export var pop_stream: AudioStream
@export var deflect_stream: AudioStream

var direction := Vector2.RIGHT
## Aimed ahead of the player (NelvarCloudRay.lead_target()): a dark core.
var lead := false
## Where its cross is on the ground; Vector2.INF: none (or it is past it).
var mark_at := Vector2.INF
var _deflected := false
var _popped := false
var _travelled := 0.0
var _age := 0.0
var _tail_left := 0.0
var _shown := -1
var _dust: NelvarRunnerDust

@onready var visual: Node2D = $Visual
@onready var sprite: Sprite2D = $Visual/Sprite
@onready var shadow_sprite: Sprite2D = $Shadow
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	var circle := collision_shape.shape as CircleShape2D
	if not is_equal_approx(circle.radius, radius):
		circle = circle.duplicate() as CircleShape2D
		circle.radius = radius
		collision_shape.shape = circle
	sprite.scale = Vector2.ONE * pixel_size
	shadow_sprite.scale = Vector2.ONE * pixel_size
	shadow_sprite.texture = NelvarEnemyArt.texture("cloud_bolt|shadow|%s|%d|%s" % [radius, pixel_size, shadow_color],
		NelvarEnemyArt.shadow.bind(Vector2(radius * 0.7, radius * 0.3) / pixel_size, shadow_color))
	_dust = preload("res://enemies/runner/runner_dust.gd").new()
	add_child(_dust)
	body_entered.connect(_on_body_entered)
	area_entered.connect(_on_area_entered)
	_update_visual()


## From `origin` (the point under the ray) toward `way`.
func launch(origin: Vector2, way: Vector2) -> void:
	global_position = origin
	if way.length_squared() > 0.0001:
		direction = way.normalized()


func is_deflected() -> bool:
	return _deflected


func _physics_process(delta: float) -> void:
	if _popped:
		return
	_age += delta
	var step := direction * speed * delta
	global_position += step
	_travelled += step.length()
	if _travelled >= max_distance:
		_pop(false)
		return
	# Past its aim (or turned back): the cross goes.
	if mark_at != Vector2.INF and (_deflected or (mark_at - global_position).dot(direction) < -radius):
		mark_at = Vector2.INF
		queue_redraw()
	if not _deflected:
		_check_player()


func _process(delta: float) -> void:
	if _popped:
		return
	_tail_left -= delta
	if _tail_left <= 0.0:
		_tail_left = TAIL_GAP
		var at := global_position + Vector2(0.0, -float_height) - direction * radius * 0.8
		_dust.emit(at + Vector2(randf_range(-3, 3), randf_range(-3, 3)), -direction * 20.0,
			tail_color, randf_range(0.25, 0.4), 2 if randf() < 0.4 else 1, 6.0)
	_update_visual()
	if mark_at != Vector2.INF:
		queue_redraw()


# A cross of cloud on the ground where a lead clot is aimed, a dark twin under it.
func _draw() -> void:
	if mark_at == Vector2.INF:
		return
	var texel := float(pixel_size)
	var center := mark_at - global_position
	var pulse := 0.75 + 0.25 * sin(_age * 14.0)
	for k in range(-3, 4):
		for s in [-1.0, 1.0]:
			var at: Vector2 = center + Vector2(k, k * s) * texel
			var cell := ((global_position + at) / texel).floor() * texel - global_position
			draw_rect(Rect2(cell + Vector2(0.0, texel), Vector2(texel, texel)), mark_dark)
			draw_rect(Rect2(cell, Vector2(texel, texel)), Color(mark_color, mark_color.a * pulse))


# Polled every frame, not on body_entered: a player who flies into the clot and lands in
# it is still hit.
func _check_player() -> void:
	for body in get_overlapping_bodies():
		if not body.is_in_group(&"player"):
			continue
		if body.has_method("is_dead") and body.call("is_dead"):
			continue
		if body.has_method("is_flight_protected") and body.call("is_flight_protected"):
			continue
		if body.has_method("take_damage"):
			body.call("take_damage", damage, global_position)
		_pop(true)
		return


## LMB shot: it bursts (a deflected one is no longer on its layer).
func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
	if not _deflected:
		_pop(true)


## RMB wave: on the way the wave goes, as fast, against the enemies.
func deflect(wave_direction: Vector2, _style := &"wind") -> void:
	if _popped or _deflected or wave_direction.length_squared() < 0.0001:
		return
	_deflected = true
	direction = wave_direction.normalized()
	_travelled = 0.0
	# Called from a physics signal: layers only deferred.
	set_deferred("collision_layer", LAYER_PLAYER_ATTACKS)
	set_deferred("collision_mask", LAYER_WORLD | LAYER_ENEMIES)
	NelvarOneShotSound.play(get_parent(), deflect_stream, global_position, -3.0)
	_shown = -1
	_update_visual()


func _on_body_entered(body: Node) -> void:
	if _popped or body.is_in_group(&"player"):
		return
	var collision_object := body as CollisionObject2D
	if collision_object == null:
		return
	if collision_object.collision_layer & LAYER_ENEMIES != 0:
		if _deflected and body.has_method("take_damage"):
			body.call("take_damage", deflected_damage, global_position - direction * 20.0)
			_pop(true)
		return
	if collision_object.collision_layer & LAYER_WORLD != 0 \
			and collision_object.collision_layer & NelvarGround.EDGE_LAYER == 0:
		_pop(true)


func _on_area_entered(area: Area2D) -> void:
	# A deflected clot bursts the enemies' clots and bubbles it meets, and itself.
	if _popped or not _deflected or area.collision_layer & LAYER_ENEMIES == 0:
		return
	if area.has_method("take_damage") and not (area.has_method("is_deflected") and area.call("is_deflected")):
		area.call("take_damage", 0.0)
		_pop(true)


## Bursts into puffs; `loud` on a hit, quiet at the end of its way.
func _pop(loud: bool) -> void:
	if _popped:
		return
	_popped = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	var at := global_position + Vector2(0.0, -float_height)
	var rim := wind_rim if _deflected else rim_color
	for i in (9 if loud else 5):
		var out := Vector2.from_angle(TAU * (i + randf() * 0.6) / 9.0)
		_dust.emit(at + out * randf_range(2.0, 6.0), out * randf_range(50.0, 110.0),
			[core_color, rim, tail_color][i % 3], randf_range(0.3, 0.5), 2 if i % 3 == 0 else 1, 10.0)
	var parent := get_parent()
	if parent != null:
		NelvarOneShotSound.play(parent, pop_stream, global_position, -4.0 if loud else -14.0,
			randf_range(0.95, 1.1))
		remove_child(_dust)
		parent.add_child(_dust)
		_dust.release()
	queue_free()


func _update_visual() -> void:
	if visual == null:
		return
	var frame := int(_age * 9.0) % 2
	var look := frame + (2 if _deflected else 0)
	if look != _shown:
		_shown = look
		sprite.texture = NelvarEnemyArt.texture("cloud_bolt|%d|%s|%d|%s|%s" % [look, radius, pixel_size,
			[core_color, rim_color, outline_color, wind_rim, wind_outline], lead_core if lead else null],
			_paint.bind(frame, _deflected))
	var grow := clampf(_age / maxf(grow_duration, 0.01), 0.0, 1.0)
	visual.scale = Vector2.ONE * lerpf(0.4, 1.0, grow)
	visual.position = Vector2(0.0, -roundf(float_height / pixel_size) * pixel_size)


## A lumpy ball: a dark outline, a blue rim on its lower side, a white core; the second
## frame its lumps turned.
func _paint(frame: int, deflected: bool) -> Image:
	var r := maxf(radius * 0.4, 3.0)
	var half := ceili(r) + 2
	var size := half * 2 + 1
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(half + 0.5, half + 0.5)
	var rim := wind_rim if deflected else rim_color
	var outline := wind_outline if deflected else outline_color
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5, y + 0.5) - center
			var lump := 1.0 + 0.16 * sin(atan2(d.y, d.x) * 5.0 + frame * 1.3)
			var dist := d.length() / (r * lump)
			if dist > 1.0:
				continue
			var color := core_color
			if lead and dist < 0.45:
				color = lead_core
			elif dist > 1.0 - 1.1 / r:
				color = outline
			elif d.y > r * 0.25 or dist > 0.72:
				color = rim
			image.set_pixel(x, y, color)
	return image
