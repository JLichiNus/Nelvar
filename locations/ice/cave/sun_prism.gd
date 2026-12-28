class_name NelvarSunPrism
extends Area2D
## A prism of Тайник's in the ice cave (NelvarCaveData.Prism, GDD §3.9): a column of clear
## ice on a socket of frost, set in the floor so that it turns. Light falling on it leaves
## it one of NelvarCaveData.PRISM_TURNS ways; a notch at its foot and a bright facet show
## which. Lit, it glows warm from inside.
##
## Any attack of the player turns it one step (at most one a TURN_GAP), the shorter way
## round toward pointing away from the Wanderer: it goes where it is pushed. Already
## pointing away from them it only rings. Locked (the light has found Тайник's mouth) it
## turns no more. This node is what the attacks hit: an area on the
## Enemies layer over its foot and its look (the player's shots and waves are areas: they
## do not notice static bodies); beside it a low solid body (the flight and the dash pass
## over it). It is no enemy: not in the "enemies" group, touching it is safe.

signal turned

const STEP := NelvarIceData.PIXEL
const TURNS := NelvarCaveData.PRISM_TURNS
## The light enters and leaves it this high over its foot (world units).
const HEART := 28.0
const FOOT_RADIUS := 14.0
const HIT_RECT := Rect2(-14.0, -60.0, 28.0, 60.0)
const TURN_GAP := 0.2
const TURN_TIME := 0.16
const OUTLINE := Color8(18, 28, 44)
const ICE := Color(0.62, 0.82, 0.94)
const ICE_LIGHT := Color(0.86, 0.95, 1.0)
const ICE_DEEP := Color(0.36, 0.56, 0.78)
const FROST := Color(0.92, 0.97, 1.0)
const SOCKET := Color(0.3, 0.42, 0.58)
const SHADOW := Color(0.08, 0.12, 0.22, 0.45)
const WARM := Color(1.0, 0.84, 0.56)
const NOTCH := Color(1.0, 0.97, 0.86)
const CHIP := Color8(196, 228, 246)
const TURN_SOUND := preload("res://assets/audio/sfx/prism_turn.wav")

## How it is turned now (0..TURNS - 1; the way TAU * turn / TURNS from east).
var turn := 0
## Light falls on it now (the beam says so).
var lit := false:
	set(value):
		if lit != value:
			lit = value
			queue_redraw()
## A preview's (NelvarVisit.preview): it does not turn until release().
var held := false
## Set for good once the puzzle is solved: blows only chip it.
var locked := false
var appearance_seed := 0

## The angle drawn (it swings to the turn's).
var _shown := 0.0
var _gap := 0.0
var _time := 0.0
var _tween: Tween
var _streak := false


func setup(start_turn: int, seed_value: int) -> void:
	turn = posmod(start_turn, TURNS)
	_shown = turn * TAU / TURNS
	appearance_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_streak = rng.randf() < 0.5


func _ready() -> void:
	collision_layer = NelvarEnemyHurtbox.LAYER
	collision_mask = 0
	monitoring = false
	var circle := CircleShape2D.new()
	circle.radius = FOOT_RADIUS
	_add_shape(self, circle, Vector2.ZERO)
	var rect := RectangleShape2D.new()
	rect.size = HIT_RECT.size
	_add_shape(self, rect, HIT_RECT.get_center())
	var solid := StaticBody2D.new()
	solid.name = "Solid"
	solid.collision_layer = NelvarObstacle.LOW_OBSTACLE_LAYER
	solid.collision_mask = 0
	var foot := CircleShape2D.new()
	foot.radius = FOOT_RADIUS - 2.0
	_add_shape(solid, foot, Vector2.ZERO)
	add_child(solid)


static func _add_shape(body: CollisionObject2D, shape: Shape2D, at: Vector2) -> void:
	var node := CollisionShape2D.new()
	node.shape = shape
	node.position = at
	body.add_child(node)


## The way the light leaves it (a unit vector).
func way() -> Vector2:
	return Vector2.from_angle(turn * TAU / TURNS)


## Turns it to `to` (no sound, no swing when `quiet`).
func set_turn(to: int, quiet := false) -> void:
	to = posmod(to, TURNS)
	if to == turn:
		return
	var from := _shown
	turn = to
	var target := turn * TAU / TURNS
	# The shorter way round.
	target = from + wrapf(target - from, -PI, PI)
	if _tween != null:
		_tween.kill()
	if quiet or not is_inside_tree():
		_shown = target
		queue_redraw()
	else:
		_tween = create_tween()
		_tween.tween_method(_swing, from, target, TURN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	turned.emit()


func _swing(angle: float) -> void:
	_shown = angle
	queue_redraw()


func release() -> void:
	held = false


func is_dead() -> bool:
	return false


## Any attack of the player: one step the shorter way toward pointing away from them.
func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
	if held or _gap > 0.0:
		return
	_gap = TURN_GAP
	if locked:
		NelvarPixelBurst.spawn(get_parent(), global_position + Vector2.UP * HEART, CHIP, 2, Vector2(30.0, 70.0), 0.35, 80.0)
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var want := posmod(turn + 1, TURNS)
	if player != null and player.global_position.distance_to(global_position) > 1.0:
		var away := (global_position - player.global_position).angle()
		want = posmod(roundi(away / (TAU / TURNS)), TURNS)
	var foot := global_position + Vector2.UP * HEART
	NelvarPixelBurst.spawn(get_parent(), foot, CHIP, 3, Vector2(40.0, 90.0), 0.4, 80.0)
	if want == turn:
		NelvarOneShotSound.play(get_parent(), TURN_SOUND, global_position, -12.0, 1.3, 0.05)
		return
	var step := 1 if posmod(want - turn, TURNS) <= TURNS / 2 else -1
	set_turn(turn + step)
	NelvarOneShotSound.play(get_parent(), TURN_SOUND, global_position, -4.0, randf_range(0.95, 1.06), 0.05)


func _process(delta: float) -> void:
	_gap = maxf(_gap - delta, 0.0)
	if lit:
		_time += delta
		# The light stays on for good: seen by nobody, it need not shimmer.
		if NelvarViewRect.sees(get_viewport(), global_position, HIT_RECT.size.y):
			queue_redraw()


func _px(x: int, y: int, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * STEP, Vector2(STEP, STEP)), color)


func _draw() -> void:
	var glow := 0.0
	if lit:
		glow = 0.55 + 0.25 * sin(_time * 5.0)
	var c := cos(_shown)
	var s := sin(_shown)
	# The shadow and the socket of frost it turns in.
	for x in range(-4, 5):
		_px(x, 0, SHADOW)
	for x in range(-3, 4):
		_px(x, -1, SOCKET if absi(x) == 3 else FROST.darkened(0.25))
	# The notch on the socket: the way the light leaves.
	var notch := Vector2i(roundi(c * 3.4), roundi(s * 1.2) - 1)
	_px(notch.x, notch.y, NOTCH.lerp(WARM, glow))
	_px(roundi(c * 4.6), roundi(s * 1.6) - 1 + (1 if s > 0.5 else 0), Color(NOTCH, 0.55))
	# The column: five columns of ice, the facet turned the way the light leaves brightest.
	var bright := clampi(roundi(c * 2.0), -2, 2)
	for x in range(-2, 3):
		var top := -12 if absi(x) <= 1 else -11
		if x == 0:
			top = -13
		_px(x, top - 1, OUTLINE)
		for y in range(top, -1):
			var color := ICE
			if x == -2:
				color = ICE_DEEP
			elif x == 2:
				color = ICE_LIGHT
			if x == bright:
				color = color.lerp(FROST, 0.75)
			elif _streak and x == -1 and y % 4 != 0:
				color = ICE_LIGHT
			if y == top:
				color = FROST
			# Lit: warm from the heart out.
			var heart := 1.0 - minf(absf(y + 7.0) / 6.0, 1.0)
			color = color.lerp(WARM, glow * (0.35 + 0.65 * heart))
			_px(x, y, color)
	for y in range(-12, -1):
		_px(-3, y, OUTLINE)
		_px(3, y, OUTLINE)
	# The bright facet facing the camera when it points down the screen, a glint when lit.
	if s > 0.3:
		_px(bright, -6, FROST)
	if lit:
		_px(0, -7, Color(1.0, 1.0, 0.94))
		_px(0, -8, Color(1.0, 0.97, 0.86))
