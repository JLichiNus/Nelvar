class_name NelvarSlagPlug
extends Area2D
## A slag plug of the volcano's Тайник (NelvarCraterData.Cache, GDD §3.9): a round lump of
## black slag with glowing seams lying on the rock of the sleeping geyser. Any attack of the
## player rolls it away from the Wanderer (as a prism of the ice cave turns away from them);
## it slows and stops after about ROLL_REACH. Rolling over an open vent (`puzzle`'s), it drops
## into it and stops it; a blow knocks it out again. Off the rock it sinks in the lava and
## comes back where it lay at first after BACK_TIME. Locked (the geyser woke) it moves no
## more. This node is what the attacks hit: an area on the Enemies layer (the player's shots
## and waves are areas: they do not notice static bodies). It is no enemy and has no body:
## the Wanderer walks past it.

signal seated(vent: int)
signal unseated(vent: int)

enum State { REST, ROLL, SEATED, SINKING, GONE }

const STEP := NelvarFireData.PIXEL
const RADIUS := 15.0
const HIT_RECT := Rect2(-16.0, -30.0, 32.0, 34.0)
## The first speed of a roll and the speed it loses a second: about ROLL_REACH in all.
const SPEED := 300.0
const DRAG := 360.0
const ROLL_REACH := SPEED * SPEED / (2.0 * DRAG)
## A vent this near its middle takes a plug rolling over it (or stopping there).
const CATCH := 26.0
const HIT_GAP := 0.2
const SINK_TIME := 0.8
const BACK_TIME := 3.0
const OUTLINE := Color8(20, 12, 14)
const SLAG := Color8(46, 38, 42)
const SLAG_LIT := Color8(84, 72, 74)
const SLAG_DARK := Color8(30, 24, 28)
const SEAM := Color8(236, 110, 44)
const SEAM_HOT := Color8(255, 200, 96)
const SHADOW := Color(0.06, 0.02, 0.02, 0.45)
const CHIP := Color8(120, 96, 90)
const ROLL_SOUND := preload("res://assets/audio/sfx/boulder_roll.tres")
const SEAT_SOUND := preload("res://assets/audio/sfx/boulder_land.tres")
const SINK_SOUND := preload("res://assets/audio/sfx/boulder_sink.tres")

## The puzzle (NelvarSleepingGeyser): on_rock(point), free_vent_near(point, reach),
## vent_at(index).
var puzzle: Node
var state := State.REST
## Where it lay at first and comes back to from the lava.
var home := Vector2.ZERO
var velocity := Vector2.ZERO
## The vent it stops (-1: none).
var vent := -1
## A preview's (NelvarVisit.preview): it does not move until release().
var held := false
## Set for good once the geyser woke: blows only chip it.
var locked := false
var appearance_seed := 0

var _gap := 0.0
var _timer := 0.0
## How far it has rolled (turns its seams), how far it is sunk (0..1).
var _spin := 0.0
var _sunk := 0.0
var _seams: Array[Vector2i] = []


func setup(at: Vector2, seed_value: int) -> void:
	home = at
	appearance_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_seams.clear()
	for i in 5:
		_seams.append(Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2)))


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


func release() -> void:
	held = false


func is_dead() -> bool:
	return false


## Any attack of the player: rolls away from them (knocked out of a vent first).
func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
	if held or _gap > 0.0 or state == State.SINKING or state == State.GONE:
		return
	_gap = HIT_GAP
	if locked:
		NelvarPixelBurst.spawn(get_parent(), global_position + Vector2.UP * 10.0, CHIP, 2, Vector2(30.0, 70.0), 0.35, 80.0)
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var away := Vector2.from_angle(randf() * TAU)
	if player != null and player.global_position.distance_to(global_position) > 1.0:
		away = player.global_position.direction_to(global_position)
	push(away)


## Rolls off along `direction` at SPEED (out of its vent if it stops one).
func push(direction: Vector2) -> void:
	if state == State.SEATED:
		var was := vent
		vent = -1
		_sunk = 0.0
		unseated.emit(was)
	state = State.ROLL
	velocity = direction.normalized() * SPEED
	NelvarPixelBurst.spawn(get_parent(), global_position + Vector2.UP * 8.0, CHIP, 3, Vector2(40.0, 90.0), 0.4, 80.0)
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), ROLL_SOUND, global_position, -6.0, randf_range(1.1, 1.25), 0.05)


## Into vent `index` at once, quietly (the console's /cache solve, the tests).
func seat(index: int) -> void:
	if state == State.SEATED:
		unseated.emit(vent)
	state = State.SEATED
	velocity = Vector2.ZERO
	vent = index
	_sunk = 1.0
	global_position = puzzle.call(&"vent_at", index)
	seated.emit(index)
	queue_redraw()


func _physics_process(delta: float) -> void:
	_gap = maxf(_gap - delta, 0.0)
	match state:
		State.ROLL:
			_roll(delta)
		State.SINKING:
			_timer -= delta
			_sunk = 1.0 - maxf(_timer, 0.0) / SINK_TIME
			queue_redraw()
			if _timer <= 0.0:
				state = State.GONE
				_timer = BACK_TIME
				visible = false
		State.GONE:
			_timer -= delta
			if _timer <= 0.0:
				state = State.REST
				_sunk = 0.0
				global_position = home
				visible = true
				modulate.a = 0.0
				create_tween().tween_property(self, "modulate:a", 1.0, 0.4)
				queue_redraw()


func _roll(delta: float) -> void:
	var speed := maxf(velocity.length() - DRAG * delta, 0.0)
	velocity = velocity.normalized() * speed
	var step := velocity * delta
	global_position += step
	_spin += step.length()
	queue_redraw()
	if puzzle == null:
		if speed <= 0.0:
			state = State.REST
		return
	if not bool(puzzle.call(&"on_rock", global_position)):
		state = State.SINKING
		_timer = SINK_TIME
		velocity = Vector2.ZERO
		NelvarOneShotSound.play(get_parent(), SINK_SOUND, global_position, -4.0, 1.2, 0.05)
		NelvarPixelBurst.spawn(get_parent(), global_position, SEAM_HOT, 6, Vector2(40.0, 110.0), 0.5, 120.0)
		return
	var index: int = puzzle.call(&"free_vent_near", global_position, CATCH)
	if index >= 0:
		state = State.SEATED
		velocity = Vector2.ZERO
		vent = index
		global_position = puzzle.call(&"vent_at", index)
		_sunk = 1.0
		queue_redraw()
		NelvarOneShotSound.play(get_parent(), SEAT_SOUND, global_position, -3.0, 1.15, 0.05)
		NelvarPixelBurst.spawn(get_parent(), global_position + Vector2.UP * 6.0, CHIP, 5, Vector2(30.0, 80.0), 0.45, 90.0)
		seated.emit(index)
		return
	if speed <= 0.0:
		state = State.REST


func _px(x: int, y: int, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * STEP, Vector2(STEP, STEP)), color)


## A round lump four art pixels across, its seams turning as it rolls; in a vent it sits
## half sunk with its seams glowing hotter; in the lava it goes down glowing.
func _draw() -> void:
	var drop := roundi(_sunk * 2.0)
	var glow := 0.25 + (0.5 if state == State.SEATED else 0.0) + (0.6 * _sunk if state == State.SINKING else 0.0)
	if state != State.SINKING:
		for x in range(-3, 4):
			_px(x, 1, SHADOW)
	var turn := int(_spin / (STEP * 1.5)) % 4
	for y in range(-4, 1):
		var half := 3 if y in [-3, -2, -1] else 2
		for x in range(-half, half + 1):
			var sy := y + drop
			if sy > 0:
				continue
			var color := SLAG
			if absi(x) == half or y == -4:
				color = OUTLINE
			elif x - y <= -3:
				color = SLAG_LIT
			elif x + y >= 1:
				color = SLAG_DARK
			_px(x, sy, color)
	for k in _seams.size():
		var seam := _seams[k]
		var x := posmod(seam.x + 2 + turn, 5) - 2
		var y := clampi(seam.y - 2, -3, -1) + drop
		if y > 0 or absi(x) > 2:
			continue
		_px(x, y, SEAM.lerp(SEAM_HOT, clampf(glow, 0.0, 1.0)) if k % 2 == 0 else SEAM.darkened(0.4 - glow * 0.3))
