class_name NelvarSpring
extends Node2D
## Источник (GDD §3.9): the only healing on a map, found in a Тайник. While the Wanderer
## stands in it (on foot, inside the oval `radius` across and `squash` times that tall) and
## is wounded it gives back RATE of their
## maximum health a second, POOL of the maximum in all; stepping out stops it, the rest
## waits. Healing is no wound undone: it adds nothing to the adaptation meter
## (NelvarPlayer.heal()). Spent, it goes out.
##
## The map's look (`look`, a node of the map's own) is told set_level(share left 0..1),
## set_healing(bool) and set_spent() if it has them; with none (the console's, on a map
## without its own) this node draws a ring. It is heard close by (a soft loop).

signal drained

## Share of the maximum health given back a second, and in all.
const RATE := 0.1
const POOL := 0.6
const STEP := NelvarPixelArt.PIXEL
const RING := Color(1.0, 0.78, 0.5)
const LOOP := preload("res://assets/audio/sfx/spring_bubble.wav")
const LOOP_VOLUME := -16.0
const LOOP_HEALING := -9.0
const LOOP_REACH := 700.0
## Warm motes rise off the Wanderer while it heals (seconds between).
const MOTE_GAP := 0.25

## The healing circle's radius (world units), and how much of that it reaches up and down
## (an oval under a flat look).
@export var radius := 44.0
@export var squash := 1.0

## The map's look: set_level(left: float), set_healing(on: bool), set_spent().
var look: Node2D
## Share of the Wanderer's maximum health it still holds.
var left := POOL
var spent := false
var healing := false
## A preview's (NelvarVisit.preview): silent and idle until release().
var held := false
## Health given back so far (tests).
var given := 0.0

var _sound: AudioStreamPlayer2D
var _mote := 0.0


func _ready() -> void:
	z_index = -1
	var loop := LOOP.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	_sound = AudioStreamPlayer2D.new()
	_sound.stream = loop
	_sound.bus = &"SFX"
	_sound.volume_db = LOOP_VOLUME
	_sound.max_distance = LOOP_REACH
	_sound.attenuation = 1.6
	add_child(_sound)
	if not spent and not held:
		_sound.play()


## The preview became the map played: it is heard.
func release() -> void:
	if not held:
		return
	held = false
	if not spent and is_inside_tree():
		_sound.play()


## A spring put in `on_map` at `spot` (global) with `skin` as its look, or none (the
## console's /cache here).
static func put(on_map: Node, skin: Node2D, spot: Vector2, circle_radius: float) -> NelvarSpring:
	var made := NelvarSpring.new()
	made.name = "ConsoleSpring"
	made.radius = circle_radius
	made.look = skin
	if skin != null and skin.get_parent() == null:
		made.add_child(skin)
	on_map.add_child(made)
	made.global_position = spot
	return made


func _physics_process(delta: float) -> void:
	if held or spent:
		return
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	var off := player.global_position - global_position if player != null else Vector2.INF
	var now := player != null and Vector2(off.x, off.y / squash).length() < radius \
		and not player.is_dead() and not player.is_falling() and not player.is_airborne() \
		and player.health < player.get_max_health()
	_set_healing(now)
	if not now:
		return
	var whole := player.get_max_health()
	var amount := minf(minf(RATE * delta, left) * whole, whole - player.health)
	player.heal(amount)
	given += amount
	left -= amount / whole
	if look != null and look.has_method(&"set_level"):
		look.call(&"set_level", left / POOL)
	_mote -= delta
	if _mote <= 0.0:
		_mote = MOTE_GAP
		NelvarPixelBurst.spawn(get_parent(), player.global_position + Vector2(0.0, -10.0), RING, 2,
			Vector2(20.0, 50.0), 0.7, 40.0, -120.0)
	if left <= 0.0001:
		_drain()


func _drain() -> void:
	left = 0.0
	spent = true
	_set_healing(false)
	_sound.stop()
	if look != null and look.has_method(&"set_spent"):
		look.call(&"set_spent")
	queue_redraw()
	drained.emit()


func _set_healing(on: bool) -> void:
	if on == healing:
		return
	healing = on
	_sound.volume_db = LOOP_HEALING if on else LOOP_VOLUME
	if look != null and look.has_method(&"set_healing"):
		look.call(&"set_healing", on)
	queue_redraw()


## With no look of the map's: a warm ring, bright while it holds, faint once spent.
func _draw() -> void:
	if look != null:
		return
	var color := Color(RING, 0.3 if spent else (0.95 if healing else 0.75))
	var cell := Vector2.ONE * STEP
	var cells := int(TAU * radius / STEP)
	for i in cells:
		var at := (Vector2.from_angle(TAU * i / cells) * radius / STEP).round() * STEP
		draw_rect(Rect2(at - cell * 0.5, cell), color)
	if not spent:
		draw_circle(Vector2.ZERO, radius - STEP, Color(RING, 0.12 * left / POOL))
