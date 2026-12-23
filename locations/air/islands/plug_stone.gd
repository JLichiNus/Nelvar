class_name NelvarPlugStone
extends Area2D
## A plug stone of the islands' Тайник (NelvarWorldData.Cache, GDD §3.9): a round stone of the
## islands' lavender rock, grooved by the wind, lying in its pit on a stone island; the same
## stone as the boulders round the hub's vent. The Wanderer rolls it by walking into it, and any
## attack of theirs (a blow, a shot, a wave) knocks it away from them, about ROLL_REACH;
## enemies do not move it. It rolls on islands only: off one (over the sky) it falls through
## the clouds and lies in its pit again BACK_TIME later, unless a wind current of a link takes
## it (NelvarWindCurrent: rolled into its mouth or off the shore into it): it rides it across, as
## the Wanderer does, and rolls on where the current sets it down. Trunks and rocks stop it.
## Rolled into a running earth spout by the hub's vent (NelvarEarthSpout, NelvarSkyPipe) it
## wedges in its crack for good. Behind a tree's crown it shows through as an outline
## (NelvarOcclusionOutline), as the earth spouts and the enemies do.
##
## This node is what the attacks hit: an area on the Enemies layer (the player's shots and
## waves are areas: they do not notice static bodies). It has no body: nothing bumps into it.

signal seated(socket: int)

enum State { REST, ROLL, CARRIED, SEATED, FALL, GONE }

const STEP := NelvarPixelArt.PIXEL
const RADIUS := 27.0
const HIT_RECT := Rect2(-30.0, -58.0, 60.0, 62.0)
## The stone's rows (art px), top down to the ground: half its width in each.
const HALVES: Array[int] = [2, 4, 5, 5, 6, 6, 6, 6, 6, 5, 5, 4, 2]
## Rows between one groove and the next of the same, round the stone.
const GROOVE_EVERY := 9
## The first speed of a knock and the speed it loses a second: about ROLL_REACH in all.
const SPEED := 300.0
const DRAG := 360.0
const ROLL_REACH := SPEED * SPEED / (2.0 * DRAG)
## Walked into, it rolls a little faster than the Wanderer walks, so it keeps ahead.
const PUSH_LEAD := 1.12
const HIT_GAP := 0.2
## An earth spout this near its middle takes it.
const CATCH := 26.0
## In a current: how high it hangs; the share of the current's speed it rolls on with, set down.
const RIDE_LIFT := 14.0
const RIDE_KEEP := 0.35
## Seated, it sits this many art px down in the earth spout's crack, its foot hidden in it.
const SEAT_SINK := 4
const FALL_TIME := 0.7
const BACK_TIME := 3.0
const STONE := NelvarPropPainter.STONE
const OUTLINE := NelvarPropPainter.STONE_OUTLINE
const GROOVE := NelvarPropPainter.STONE_CRACK
## The wind's grooves: a dark furrow with a worn bright lip over it (what tells it from a rock).
const GROOVE_LIP := Color("eef0f8")
const PIT := Color(0.33, 0.3, 0.4, 0.55)
const PIT_RIM := Color("8a8072")
const SHADOW := NelvarPixelArt.SHADOW
const CHIP := Color("b0b6c6")
const ROLL_SOUND := preload("res://assets/audio/sfx/boulder_roll.tres")
const LAND_SOUND := preload("res://assets/audio/sfx/boulder_land.tres")

## Which of Тайник's stones it is (NelvarWorldData.Cache.stones), and its pit.
var index := 0
var home := Vector2.ZERO
var world: NelvarWorldData
var forest: NelvarForestData
var props: NelvarPropData
## The hub (NelvarSkyPipe) and the currents that carry it (NelvarWindCurrent: the links').
var pipe: Node
var currents: Array = []
var state := State.REST
var velocity := Vector2.ZERO
## The earth spout it stops (-1: none).
var socket := -1
## A preview's (NelvarVisit.preview): it does not move until release().
var held := false
## Times it fell through the clouds (tests).
var falls := 0

var _timer := 0.0
## The current carrying it, which way, how far along it, how far off its middle.
var _current: NelvarWindCurrent
var _sense := 1.0
var _along := 0.0
var _off := 0.0
var _gap := 0.0
## How far it has rolled (turns its grooves), how high it is drawn, how far down in a
## crack (art px; 0: whole on the ground).
var _spin := 0.0
var _lift := 0.0
var _sunk := 0
var _grooves: Array[int] = []


func setup(at: Vector2, seed_value: int) -> void:
	home = at
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_grooves.clear()
	for i in 3:
		_grooves.append(rng.randi_range(0, GROOVE_EVERY - 1))


func _ready() -> void:
	collision_layer = NelvarEnemyHurtbox.LAYER
	collision_mask = 0
	monitoring = false
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	var foot := CollisionShape2D.new()
	foot.shape = circle
	add_child(foot)
	var rect := RectangleShape2D.new()
	rect.size = HIT_RECT.size
	var body := CollisionShape2D.new()
	body.shape = rect
	body.position = HIT_RECT.get_center()
	add_child(body)
	var outline := NelvarOcclusionOutline.new()
	outline.name = "Outline"
	outline.sources.append(self)
	outline.outline_color = NelvarEarthSpout.SEEN_OUTLINE
	outline.fill_color = NelvarEarthSpout.SEEN_FILL
	add_child(outline)


func release() -> void:
	held = false


func is_dead() -> bool:
	return false


## Any attack of the player: rolls away from them. Seated or in a current it only chips.
func take_damage(_amount: float, _from_point: Vector2 = Vector2.INF) -> void:
	if held or _gap > 0.0:
		return
	_gap = HIT_GAP
	if state != State.REST and state != State.ROLL:
		if state == State.SEATED or state == State.CARRIED:
			_chips(2)
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var away := Vector2.from_angle(randf() * TAU)
	if player != null and player.global_position.distance_to(global_position) > 1.0:
		away = player.global_position.direction_to(global_position)
	push(away * SPEED)


## Rolls off at `push` (world units a second).
func push(push_velocity: Vector2) -> void:
	if state != State.REST and state != State.ROLL:
		return
	var fresh := state == State.REST or velocity.length() < SPEED * 0.5
	state = State.ROLL
	velocity = push_velocity
	if fresh:
		_chips(3)
		if is_inside_tree():
			NelvarOneShotSound.play(get_parent(), ROLL_SOUND, global_position, -6.0, randf_range(0.9, 1.05), 0.15)


## Into earth spout `at_socket` at once, quietly (the console's /cache solve, the tests).
func seat(at_socket: int) -> void:
	state = State.SEATED
	velocity = Vector2.ZERO
	socket = at_socket
	_sunk = SEAT_SINK
	_lift = 0.0
	visible = true
	modulate.a = 1.0
	global_position = pipe.call(&"socket_at", at_socket)
	queue_redraw()
	seated.emit(at_socket)


## Taken by `current` (a link's wind current) where it is: it rides it to the end away from
## where it rolled in.
func ride(current: NelvarWindCurrent) -> void:
	var at := current.locate(global_position)
	state = State.CARRIED
	_current = current
	_sense = current.sense_at(global_position, velocity)
	_along = at.x
	_off = at.y
	_sunk = 0
	velocity = Vector2.ZERO


func _physics_process(delta: float) -> void:
	_gap = maxf(_gap - delta, 0.0)
	if held:
		return
	match state:
		State.REST:
			_walked_into()
		State.ROLL:
			_walked_into()
			_roll(delta)
		State.CARRIED:
			_ride(delta)
		State.FALL:
			_timer -= delta
			_lift = -(1.0 - _timer / FALL_TIME) * 60.0
			modulate.a = clampf(_timer / FALL_TIME, 0.0, 1.0)
			queue_redraw()
			if _timer <= 0.0:
				state = State.GONE
				_timer = BACK_TIME
				visible = false
		State.GONE:
			_timer -= delta
			if _timer <= 0.0:
				_back_home()


## The Wanderer walking into it (on foot) rolls it ahead of them.
func _walked_into() -> void:
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null or player.is_dead() or player.is_falling() or player.is_airborne():
		return
	var off := global_position - player.global_position
	var touch := NelvarPlayer.BODY_RADIUS + RADIUS
	if off.length() >= touch or off.length() < 0.5:
		return
	var walk := player.velocity
	if walk.length() < 10.0 or walk.dot(off) <= 0.0:
		return
	var way := off.normalized()
	var speed := maxf(velocity.dot(way), walk.length() * PUSH_LEAD)
	global_position = player.global_position + way * touch
	push(way * speed)


func _roll(delta: float) -> void:
	var speed := maxf(velocity.length() - DRAG * delta, 0.0)
	velocity = velocity.normalized() * speed if speed > 0.0 else Vector2.ZERO
	var step := velocity * delta
	var next := global_position + step
	if not _clear(next):
		# A trunk or a rock: it stops against it.
		velocity = Vector2.ZERO
		state = State.REST
		return
	global_position = next
	_spin += step.length()
	queue_redraw()
	var over_sky := world != null and world.island_at(global_position) < 0
	for current: NelvarWindCurrent in currents:
		if current.takes(global_position, over_sky):
			ride(current)
			return
	if over_sky:
		_fall()
		return
	if pipe != null:
		var at: int = pipe.call(&"free_socket_near", global_position, CATCH)
		if at >= 0:
			_seat_now(at)
			return
	if speed <= 0.0:
		state = State.REST


func _clear(point: Vector2) -> bool:
	return (forest == null or forest.has_clearance(point, RADIUS * 0.6)) \
		and (props == null or props.has_clearance(point, RADIUS * 0.6))


func _seat_now(at_socket: int) -> void:
	NelvarOneShotSound.play(get_parent(), LAND_SOUND, global_position, -3.0, 1.1, 0.05)
	seat(at_socket)
	_chips(5)
	pipe.call(&"plug", at_socket)


## Along its current, drawn to its middle, hanging over it; at its end it is set down and
## rolls on (into an earth spout, too).
func _ride(delta: float) -> void:
	if not is_instance_valid(_current):
		_fall()
		return
	_along += NelvarWindCurrent.SPEED * _sense * delta
	_current.blow(_sense)
	_off = move_toward(_off, 0.0, NelvarWindCurrent.SPEED * 0.1 * delta)
	var way := _current.way_at(_along)
	global_position = _current.point_at(_along) - way.orthogonal() * _off
	_lift = move_toward(_lift, RIDE_LIFT, 60.0 * delta)
	_spin += delta * 260.0
	queue_redraw()
	if not _current.ends(_along, _sense):
		return
	_current = null
	_lift = 0.0
	if world != null and world.island_at(global_position) < 0:
		_fall()
		return
	NelvarOneShotSound.play(get_parent(), LAND_SOUND, global_position, -4.0, 0.95, 0.05)
	NelvarPixelBurst.spawn(get_parent(), global_position, CHIP, 6, Vector2(40.0, 100.0), 0.45, 120.0)
	state = State.ROLL
	velocity = way * NelvarWindCurrent.SPEED * _sense * RIDE_KEEP


func _fall() -> void:
	state = State.FALL
	falls += 1
	_timer = FALL_TIME
	velocity = Vector2.ZERO


func _back_home() -> void:
	state = State.REST
	global_position = home
	_lift = 0.0
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.4)
	queue_redraw()


func _chips(count: int) -> void:
	if is_inside_tree():
		NelvarPixelBurst.spawn(get_parent(), global_position + Vector2.UP * 16.0, CHIP, count,
			Vector2(30.0, 80.0), 0.4, 80.0)


func _px(on: CanvasItem, x: int, y: int, color: Color) -> void:
	# Seated, on the earth spout's own grid (its crack's middle column is x 0).
	var half := 0.0 if _sunk > 0 else STEP * 0.5
	on.draw_rect(Rect2(Vector2(x, y) * STEP - Vector2(half, 0.0), Vector2(STEP, STEP)), color)


## A round stone thirteen art pixels across, lit from the upper right, its wind grooves turning
## as it rolls; its shadow on the ground under it (smaller the higher it flies); seated, it is
## wedged in the earth spout's crack, in front of the mound: its foot down in the crack, its
## bottom on the water there.
func _draw() -> void:
	if state != State.FALL and state != State.GONE and _sunk == 0:
		var shrink := clampi(roundi(_lift / 50.0), 0, 3)
		for x in range(-6 + shrink, 7 - shrink):
			_px(self, x, 0, SHADOW)
			if absi(x) < 5 - shrink:
				_px(self, x, -1, SHADOW)
	_draw_stone(self, false)


## Its outline's source (NelvarOcclusionOutline): where it is drawn, and its silhouette (the
## stone, not its shadow).
func outline_rect() -> Rect2:
	var up := roundi(_lift / STEP)
	return Rect2(Vector2(-7.0, -HALVES.size() - 1.0 - up) * STEP, Vector2(15.0, HALVES.size() + 2.0) * STEP)


func draw_outline(on: CanvasItem) -> void:
	_draw_stone(on, true)


## The stone on `on`, `plain`: all white (the outline's silhouette).
func _draw_stone(on: CanvasItem, plain: bool) -> void:
	var up := roundi(_lift / STEP)
	var turn := int(_spin / (STEP * 1.6))
	var top := -HALVES.size()
	var middle := (top - 1) * 0.5
	var size := HALVES.size() * 0.5
	for y in range(top, 0):
		if y + _sunk > 0:
			continue
		var half := HALVES[y - top]
		for x in range(-half, half + 1):
			if plain:
				_px(on, x, y + _sunk - up, Color.WHITE)
				continue
			var local := Vector2(x / size, (y - middle) / size)
			var color: Color
			if absi(x) == half or y == top:
				color = OUTLINE
			else:
				var level := 0.55 + 0.3 * local.x - 0.35 * local.y
				color = NelvarPixelArt.ramp(STONE, level, Vector2i(x, y))
				# The grooves the wind wore in it, sliding round as it rolls.
				for groove in _grooves:
					var row := posmod(y + turn + groove, GROOVE_EVERY)
					if absi(x) < half - 1 and (row == 0 or row == GROOVE_EVERY - 1 and x > -half + 1):
						color = GROOVE if row == 0 else GROOVE_LIP
			_px(on, x, y + _sunk - up, color)


## The shallow pit a plug stone lies in at first (NelvarWorldData.Cache.homes): bare earth in
## the grass, a lip of pale soil round it. Flat on the ground, under the actors.
class Pit:
	extends Node2D

	func _ready() -> void:
		z_index = -1

	func _draw() -> void:
		for y in range(-5, 6):
			for x in range(-10, 11):
				var local := Vector2(x / 10.0, y / 4.8)
				var out := local.length()
				if out > 1.0:
					continue
				var color := PIT if out < 0.72 else PIT_RIM
				if out >= 0.72 and y < 0:
					color = color.darkened(0.15)
				draw_rect(Rect2(Vector2(x, y) * STEP - Vector2.ONE * STEP * 0.5, Vector2(STEP, STEP)), color)
