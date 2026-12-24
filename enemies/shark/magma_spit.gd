class_name NelvarMagmaSpit
extends Area2D
## A clot of magma spat by the Fire Shark (NelvarShark). It arcs high to where the player
## stood when it was spat and splashes there. The node is its shadow on the ground (the
## clot flies above it), on the Enemies layer so the wave finds it.
##
## - Its mark shows from the first frame of the flight. On the volcano the mark is a blot
##   of lava (NelvarLavaSplashes.add_blot through NelvarGround.landing_host): the rock
##   cracks until it lands, then the blot hits and leaves fresh lava like a Fire Hopper's.
##   With no room for a blot (their cap, a sinking stone, no crater) it draws its own
##   mark, a dark circle with a smouldering rim growing to the landing, and hits by itself.
## - LMB shots pass under it: it is high in the air.
## - The RMB wave turns it (deflect): it flies on the wave's way and comes down there,
##   burning the enemies it lands on, the shark too if it is still out of the lava.
## - Falling on a far seam of a lava bubble (the "magma_catchers" group:
##   NelvarLavaBubble.catch_magma()) it burns the seam through; no lava is left there (the
##   volcano gives no blot by a bubble).

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const DUST_SCRIPT := preload("res://enemies/runner/runner_dust.gd")

@export var radius: float = 30.0
@export var damage: float = 10.0
## A deflected clot burns enemies this much where it lands.
@export var deflected_damage: float = 20.0
@export var deflect_distance: float = 220.0
## A deflected clot is in the air at least this long more.
@export var min_deflect_flight: float = 0.45

@export_category("Visual")
@export_range(1, 8, 1) var pixel_size: int = 3
@export var crust_color := Color("2a1d18")
@export var core_color := Color("ffd36b")
@export var glow_color := Color("ff8a2a")
@export var outline_color := Color("0d0806")
@export var mark_dark := Color(0.1, 0.03, 0.02, 0.55)
@export var mark_rim := Color(1.0, 0.5, 0.18, 0.95)
@export var shadow_color := Color(0.0, 0.0, 0.0, 0.3)

@export_category("Sound")
@export var splat_stream: AudioStream
@export var deflect_stream: AudioStream

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _flight := 1.0
var _height := 70.0
var _start_lift := 30.0
var _age := 0.0
var _lift := 0.0
var _landed := false
var _deflected := false
var _ground: NelvarGround
## The volcano's blot that marks its landing, or null (its own mark then).
var _blot: Node2D
var _host: Object
var _trail_left := 0.0
var _dust: NelvarRunnerDust
var _mark: Mark

@onready var visual: Node2D = $Visual
@onready var sprite: Sprite2D = $Visual/Sprite
@onready var shadow_sprite: Sprite2D = $Shadow


## A dark ring on the ground where the clot will land, growing to its size (its own mark,
## when the volcano gives no blot).
class Mark extends Node2D:
	var radius := 30.0
	var progress := 0.0
	var dark := Color(0.1, 0.03, 0.02, 0.55)
	var rim := Color(1.0, 0.5, 0.18, 0.95)

	func _ready() -> void:
		z_index = -1

	func _draw() -> void:
		var r := radius * lerpf(0.35, 1.0, progress)
		draw_circle(Vector2.ZERO, r, Color(dark, dark.a * lerpf(0.5, 1.0, progress)))
		var steps := maxi(16, ceili(TAU * r / TEXEL))
		for i in steps:
			if i % 4 == 3:
				continue
			var at := Vector2.from_angle(TAU * i / steps) * r
			var cell := ((global_position + at) / TEXEL).floor() * TEXEL - global_position
			draw_rect(Rect2(cell + Vector2(0, TEXEL), Vector2(TEXEL, TEXEL)), dark)
			draw_rect(Rect2(cell, Vector2(TEXEL, TEXEL)), Color(rim, rim.a * lerpf(0.4, 1.0, progress)))


func _ready() -> void:
	monitoring = false
	sprite.scale = Vector2.ONE * pixel_size
	sprite.texture = NelvarEnemyArt.texture("magma_spit|%d|%s" % [pixel_size,
		[crust_color, core_color, glow_color, outline_color]], _paint)
	shadow_sprite.scale = Vector2.ONE * pixel_size
	shadow_sprite.texture = NelvarEnemyArt.texture("magma_spit_shadow|%s" % shadow_color,
		NelvarEnemyArt.shadow.bind(Vector2(2.6, 1.0), shadow_color))
	_dust = DUST_SCRIPT.new()
	add_child(_dust)


## From `from` (the shark's mouth over the lava, `lift` above it) to `to` on the ground, in
## `flight` seconds, `height` high at the top of the arc.
func launch(from: Vector2, to: Vector2, flight: float, height: float, lift: float, ground: NelvarGround) -> void:
	_from = from
	_to = to
	_flight = maxf(flight, 0.1)
	_height = height
	_start_lift = lift
	_ground = ground
	global_position = from
	if ground != null and is_instance_valid(ground.landing_host):
		_host = ground.landing_host
	_mark_landing(_flight)
	_update_flight()


## Where it will land.
func target() -> Vector2:
	return _to


func is_deflected() -> bool:
	return _deflected


## LMB shots pass under it (NelvarWindProjectile lets through what bends shots).
func bend_shot(_shot: Node) -> void:
	pass


## RMB wave: on along the wave's way, down deflect_distance further.
func deflect(wave_direction: Vector2, _style := &"wind") -> void:
	if _landed or _deflected:
		return
	_deflected = true
	var way := wave_direction.normalized()
	if way == Vector2.ZERO:
		way = (_to - _from).normalized()
	var left := maxf(_flight - _age, min_deflect_flight)
	_from = global_position
	_to = global_position + way * deflect_distance
	_start_lift = _lift
	_height = maxf(_height * 0.5, 30.0)
	_flight = left
	_age = 0.0
	if _blot != null and _host != null and is_instance_valid(_blot):
		_host.call("cancel_blot", _blot)
	_blot = null
	_mark_landing(left)
	NelvarOneShotSound.play(get_parent(), deflect_stream, global_position, -3.0)


func _physics_process(delta: float) -> void:
	if _landed:
		return
	_age += delta
	_update_flight()
	_trail_left -= delta
	if _trail_left <= 0.0:
		_trail_left = 0.04
		_dust.emit(global_position + Vector2(randf_range(-3, 3), -_lift + randf_range(-3, 3)),
			Vector2(randf_range(-15, 15), randf_range(-10, 10)), [glow_color, core_color][randi() % 2],
			randf_range(0.2, 0.35), 1, -20.0)
	if _age >= _flight:
		_land()


func _update_flight() -> void:
	var t := clampf(_age / _flight, 0.0, 1.0)
	global_position = _from.lerp(_to, t)
	_lift = lerpf(_start_lift, 0.0, t) + 4.0 * _height * t * (1.0 - t)
	if visual != null:
		visual.position = Vector2(0.0, -roundf(_lift / pixel_size) * pixel_size)
		shadow_sprite.scale = Vector2.ONE * pixel_size * lerpf(0.6, 1.2, t)
	if _mark != null:
		_mark.global_position = _to
		_mark.progress = t
		_mark.queue_redraw()


## The blot of the volcano where it can be (firm ground or a steady floe, room for it),
## else its own mark.
func _mark_landing(lead: float) -> void:
	if _mark != null:
		_mark.queue_free()
		_mark = null
	if _host != null and _ground != null and _host.call("can_add_blot") and _ground.is_safe_landing(_to):
		_blot = _host.call("add_blot", _to, radius, lead, self, damage)
	if _blot != null:
		return
	_mark = Mark.new()
	_mark.radius = radius
	_mark.dark = mark_dark
	_mark.rim = mark_rim
	_mark.top_level = true
	add_child(_mark)
	_mark.global_position = _to


func _land() -> void:
	_landed = true
	set_deferred("monitorable", false)
	var at := _to
	for node in get_tree().get_nodes_in_group(&"magma_catchers"):
		if bool(node.call(&"catch_magma", at, radius)):
			break
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	# The volcano's blot hits the player by itself.
	if _blot == null and not _deflected and player != null and not player.is_airborne() \
			and not player.is_falling() and at.distance_to(player.global_position) < radius + NelvarPlayer.BODY_RADIUS:
		player.take_damage(damage, at)
	if _deflected:
		for node in get_tree().get_nodes_in_group(&"enemies"):
			var enemy := node as NelvarEnemy
			if enemy == null or enemy.is_dead() or enemy.is_hidden():
				continue
			# Enemies on the ground the volcano's blot burns itself.
			if _blot != null and not enemy.is_airborne():
				continue
			if enemy.global_position.distance_to(at) < radius + 10.0:
				enemy.take_damage(deflected_damage)
	for i in 12:
		var way := Vector2.from_angle(randf() * TAU)
		_dust.emit(at + way * randf_range(2.0, radius * 0.6), way * randf_range(40.0, 130.0) + Vector2(0, -60),
			[glow_color, core_color, crust_color][i % 3], randf_range(0.35, 0.7), 1 + i % 2, -150.0)
	NelvarOneShotSound.play(get_parent(), splat_stream, at, -3.0, randf_range(0.95, 1.05), 0.0)
	var parent := get_parent()
	if parent != null and is_instance_valid(_dust):
		remove_child(_dust)
		parent.add_child(_dust)
		_dust.release()
	queue_free()


# A lump of dark crust round a bright core, ~6 texels.
func _paint() -> Image:
	var size := 8
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(4.0, 4.0)
	for y in size:
		for x in size:
			var d := (Vector2(x + 0.5, y + 0.5) - center).length()
			if d > 3.6:
				continue
			var color := outline_color
			if d < 1.4:
				color = core_color
			elif d < 2.3:
				color = glow_color
			elif d < 3.0:
				color = crust_color if (x + y) % 3 != 0 else glow_color
			image.set_pixel(x, y, color)
	return image
