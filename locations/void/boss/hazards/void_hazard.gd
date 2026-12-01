class_name NelvarVoidHazard
extends Node2D
## What the Only One leaves on the arena. Every hazard shows itself before it hurts
## (a crack before the rift opens, a vortex before the pull bursts, faint sectors
## before the collapse), checks the player itself and frees itself when done.
## Damage goes through NelvarPlayer.take_damage, so flight and the short
## invulnerability after a hit protect as usual. All hazards are in the group
## "void_hazards" and are cleared when the boss dies.
##
## Each hazard draws twice: the Void itself (dark, normal blending) and its light
## (`_draw_glow`, added on top), and casts violet light on the arena, throws pixel
## sparks and shakes the screen when it strikes (NelvarVoidFx).
##
## The base of every hazard; each kind is its own script in this folder.

const VOID := Color(0.02, 0.0, 0.05)
const VIOLET := NelvarVoidFx.VIOLET
const PALE := NelvarVoidFx.PALE
const DEEP := NelvarVoidFx.DEEP
const GRID := 3.0

var player: NelvarPlayer
var damage := 20.0
var age := 0.0
var _glow: Node2D
## Whether this kind draws its dark part at all (_draw); half of them only glow.
var _draws_dark := false

func _init() -> void:
	add_to_group("void_hazards")
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _ready() -> void:
	_glow = Node2D.new()
	_glow.name = "Glow"
	_glow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = add
	_glow.draw.connect(_draw_glow)
	add_child(_glow)
	_draws_dark = has_method(&"_draw")
	_setup()

func _physics_process(delta: float) -> void:
	age += delta
	_step(delta)

func _process(_delta: float) -> void:
	if _draws_dark:
		queue_redraw()
	_glow.queue_redraw()

func _setup() -> void:
	pass

func _step(_delta: float) -> void:
	pass

func _draw_glow() -> void:
	pass

## Hurts the player; true if they really lost health (not in flight, not invulnerable,
## not falling).
func hurt() -> bool:
	if not is_instance_valid(player) or player.is_falling():
		return false
	var before := player.health
	player.take_damage(damage, global_position)
	return player.health < before

func player_point() -> Vector2:
	return player.global_position if is_instance_valid(player) else Vector2.INF

## True on the one frame whose step [age - delta, age) holds `time`
## (so a time of 0 is caught on the first frame).
func passed(time: float, delta: float) -> bool:
	return time >= age - delta and time < age

## A one-shot sound at `at` (local), left in the hazard layer so it outlives
## this hazard.
func sound(name: StringName, at := Vector2.ZERO, volume := 0.0, pitch := 1.0) -> void:
	NelvarBossSound.play(name, get_parent(), to_global(at), volume, pitch)

## Stops a continuous emitter after `delay` (its last sparks still finish).
## The particles' own tween: freed with them, so nothing resumes on a freed hazard.
func _stop_later(particles: CPUParticles2D, delay: float) -> void:
	particles.create_tween().tween_callback(particles.set.bind(&"emitting", false)) \
		.set_delay(maxf(delay, 0.0))

## A filled quad as two triangles: never fails to triangulate, even squashed flat.
static func quad(on: CanvasItem, a: Vector2, b: Vector2, c: Vector2, d: Vector2, color: Color) -> void:
	on.draw_primitive(PackedVector2Array([a, b, c, d]), PackedColorArray([color, color, color, color]),
		PackedVector2Array())

## A square on the art grid, on this node (dark) or on its light layer.
func dot(point: Vector2, size: float, color: Color, glow := false) -> void:
	var at := (point / GRID).floor() * GRID - Vector2.ONE * floorf(size / GRID * 0.5) * GRID
	(_glow if glow else self).draw_rect(Rect2(at, Vector2.ONE * size), color)

## Pixel sparks along the line from `a` to `b` (local), thrown up off the floor.
func sparks_along(a: Vector2, b: Vector2, amount: int, color: Color, speed: float,
		lifetime: float, one_shot := true) -> CPUParticles2D:
	var particles := NelvarVoidFx.spark_emitter(color)
	particles.position = (a + b) * 0.5
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(a.distance_to(b) * 0.5, 4.0)
	particles.rotation = a.angle_to_point(b)
	particles.amount = maxi(1, amount)
	particles.lifetime = lifetime
	particles.one_shot = one_shot
	particles.explosiveness = 0.85 if one_shot else 0.0
	# Up the screen = up off the floor; local coordinates are rotated, so aim globally.
	particles.local_coords = false
	particles.direction = Vector2(0.0, -1.0).rotated(-particles.rotation)
	particles.spread = 35.0
	# Gravity is global for particles in world coordinates.
	particles.gravity = Vector2(0.0, speed * 1.4)
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed
	add_child(particles)
	particles.emitting = true
	return particles
