class_name NelvarShed
extends Node2D
## Линька (GDD §3.6): the place where someone already shed, and where the Wanderer may shed
## one stage of a mutation of their own, paying half their maximum health for it. One on a
## map, once.
##
## This node is the circle on the ground before the map's cast skin (`look`, a node of the
## map's own put among its actors: it is told set_spent() and set_dim()). The Wanderer stands
## in the circle for HOLD_TIME, on foot, and the choice opens (NelvarMutationHud.open_shed(),
## the game paused): the tiles of their mutations. A tile taken: take() — the price is paid
## at once (NelvarPlayer.pay_health(): not a wound) and the stage comes off
## (NelvarMutationDirector.shed()). Esc closes the choice with nothing paid; the Wanderer
## steps out and in again to open it once more.
##
## The circle is dim and opens nothing while the Wanderer cannot shed (state()): no
## mutation to shed, half their health or less (the price never kills, and is no cheaper for
## the wounded), a mini-boss's bar on screen. Stepping in then says why, once a stay.

signal used(mutation: NelvarMutation, stage: int)

enum State { READY, SPENT, EMPTY, WEAK, FIGHT }

## Seconds the Wanderer stands in the circle before the choice opens.
const HOLD_TIME := 1.0
## Share of the maximum health it costs; it opens only above this share.
const PRICE_SHARE := 0.5
const STEP := NelvarPixelArt.PIXEL
const HINTS := {
	State.EMPTY: "Сбрасывать нечего",
	State.WEAK: "Не хватит сил",
	State.FIGHT: "Не сейчас: идёт бой",
}
const RING := Color(0.93, 0.84, 0.58)
const RING_DIM := Color(0.62, 0.6, 0.55)
const HUM := preload("res://assets/audio/sfx/shed_hum.wav")
const CRACK := preload("res://assets/audio/sfx/shed_crack.wav")
const HUM_VOLUME := -14.0
const HUM_REACH := 900.0

## The next map made has its Линька whatever the roll (the console's /shed next): the
## generators read it, on their thread too. A map with a Линька in play (not a preview)
## clears it (taken()); the Void has none and leaves it for the map after.
static var forced := false

## The circle's radius (world units).
@export var radius := 40.0

## The map's cast skin: set_spent(), set_dim(dim: bool) if it has them.
var look: Node2D
## The map (NelvarLocation), for say(); null in a scene that is no map. Untyped: the tests
## compile this before the autoloads NelvarLocation names exist.
var map: Node
var spent := false
## A preview's (NelvarVisit.preview): silent and idle until release().
var held := false

var _held := 0.0
## False after the choice opened or a hint was said, until the Wanderer steps out.
var _armed := true
var _hinted := false
var _pulse := 0.0
var _dim := false
var _hum: AudioStreamPlayer2D


func _ready() -> void:
	z_index = -1
	var loop := HUM.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	_hum = AudioStreamPlayer2D.new()
	_hum.stream = loop
	_hum.bus = &"SFX"
	_hum.volume_db = HUM_VOLUME
	_hum.max_distance = HUM_REACH
	_hum.attenuation = 1.6
	add_child(_hum)
	if not spent and not held:
		_hum.play()


## The preview became the map played: the circle works and is heard.
func release() -> void:
	if not held:
		return
	held = false
	forced = false
	if not spent and is_inside_tree():
		_hum.play()


## A Линька put in `on_map` at `spot` (global) before `skin` (the console's /shed here: the
## maps' put_shed(); the skin is the map's to place).
static func put(on_map: Node2D, skin: Node2D, spot: Vector2, circle_radius: float) -> NelvarShed:
	var made := NelvarShed.new()
	made.name = "ConsoleShed"
	made.radius = circle_radius
	made.look = skin
	made.map = on_map
	on_map.add_child(made)
	made.global_position = spot
	return made


## A map put its Линька in play: the next one is no longer forced (a preview's waits for
## release()).
func taken() -> void:
	if not held:
		forced = false


## What the circle would do for `player` now.
func state(player: NelvarPlayer) -> State:
	if spent:
		return State.SPENT
	var director := _director(player)
	if director == null or not director.owned().any(func(entry: Dictionary) -> bool:
			return director.can_shed((entry["mutation"] as NelvarMutation).id)):
		return State.EMPTY
	if player.health <= player.get_max_health() * PRICE_SHARE:
		return State.WEAK
	if NelvarMiniBoss.any_bar_up(get_tree()):
		return State.FIGHT
	return State.READY


## The price for `player` now: half their maximum health.
static func price(player: NelvarPlayer) -> float:
	return player.get_max_health() * PRICE_SHARE


## Sheds one stage of `id` for `player`, the price paid; false if the circle cannot now (or
## `id` cannot be shed). Once.
func take(player: NelvarPlayer, id: StringName) -> bool:
	if state(player) != State.READY:
		return false
	var director := _director(player)
	var mutation := director.find(id)
	var cost := price(player)
	var stage := director.shed(id)
	if stage < 0:
		return false
	player.pay_health(cost)
	spent = true
	_hum.stop()
	NelvarOneShotSound.play(get_parent(), CRACK, global_position, 0.0, 1.0, 0.0)
	NelvarPixelBurst.spawn(get_parent(), global_position, RING, 18)
	if look != null and look.has_method(&"set_spent"):
		look.call(&"set_spent")
	queue_redraw()
	used.emit(mutation, stage)
	return true


## The choice was closed: nothing opens again until the Wanderer steps out.
func disarm() -> void:
	_armed = false
	_held = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	_pulse = fmod(_pulse + delta, TAU * 4.0)
	if held:
		return
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null or spent:
		_held = 0.0
		return
	var now := state(player)
	_set_dim(now != State.READY)
	var inside := player.global_position.distance_to(global_position) < radius \
		and not player.is_dead() and not player.is_falling() and not player.is_airborne()
	if not inside:
		_armed = true
		_hinted = false
		if _held > 0.0:
			_held = 0.0
		queue_redraw()
		return
	if not _armed:
		return
	if now != State.READY:
		_held = 0.0
		if not _hinted:
			_hinted = true
			_say(HINTS[now])
		return
	_held += delta
	queue_redraw()
	if _held >= HOLD_TIME:
		_armed = false
		_held = 0.0
		var hud := get_tree().get_first_node_in_group(NelvarMutationHud.GROUP) as NelvarMutationHud
		if hud != null:
			hud.open_shed(self, player)


func _set_dim(dim: bool) -> void:
	if dim == _dim:
		return
	_dim = dim
	if look != null and look.has_method(&"set_dim"):
		look.call(&"set_dim", dim)
	queue_redraw()


func _say(text: String) -> void:
	if map != null and map.has_method(&"say"):
		map.call(&"say", text)


func _director(player: NelvarPlayer) -> NelvarMutationDirector:
	return player.get_node_or_null(^"Mutations") as NelvarMutationDirector


func _process(_delta: float) -> void:
	if not spent and not _dim:
		queue_redraw()


## The circle as a ring of art pixels on the ground over a faint disc: bright and breathing
## while it may be used, grey when not, gone faint once spent; the hold fills the ring round
## from the top in white.
func _draw() -> void:
	var color := RING_DIM if _dim or spent else RING
	var breath := 0.5 + 0.5 * sin(_pulse * 1.5)
	var strength := 0.3 if spent else (0.7 if _dim else 0.85 + 0.15 * breath)
	var cell := Vector2.ONE * STEP
	var reach := int(radius / STEP)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var d := Vector2(x, y).length() * STEP
			if d < radius - STEP * 1.5:
				draw_rect(Rect2(Vector2(x, y) * STEP - cell * 0.5, cell), Color(color, strength * (0.1 + 0.06 * breath)))
	var cells := int(TAU * radius / STEP)
	var lit := _held / HOLD_TIME
	for i in cells:
		var angle := TAU * i / cells - PI * 0.5
		var shade := Color.WHITE if float(i) / cells < lit else color
		var at := (Vector2.from_angle(angle) * radius / STEP).round() * STEP
		draw_rect(Rect2(at - cell * 0.5, cell), Color(shade, strength))
		if not spent:
			var inner := (Vector2.from_angle(angle) * (radius - STEP) / STEP).round() * STEP
			draw_rect(Rect2(inner - cell * 0.5, cell), Color(shade, strength * 0.5))
