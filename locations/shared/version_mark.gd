class_name NelvarVersionMark
extends Node2D
## След версии (GDD §3.7): the place where the bond between the Wanderer's versions (Air,
## Earth, Fire, Ice; the player's own among them) wore this reality through (LORE §4.5): the
## version's thread leads to the reality of its own element. Its trial gives
## the next mutation's turn to that version (NelvarMutationDirector.claim_turn()): the
## queue's first owner becomes it. Three on a map, one for each version but the map's own
## (its thread leads to this same element: no hole), each once.
##
## This node is the circle on the ground; the light over it (`look`, a
## NelvarVersionMarkLook the map puts among its actors) is told set_dim(), set_active() and
## set_spent(). The Wanderer stands in the circle for HOLD_TIME and the trial begins: while
## they keep within `zone` of the mark its timer runs down (trial_time), outside it stands
## (never back), and the spawner brings its wave from round the mark
## (NelvarEnemySpawner.set_focus()). Run down: the turn is the version's, the mark is spent.
##
## The mark lets its version's reality in: the wave holds its guests (NelvarGuestKinds; none
## for the map's own version, which only `/mark` puts), and every emerge_every seconds in the zone a group of them
## comes out of the light itself, after EMERGE_WARN of the circle flickering.
##
## The circle is dim and starts nothing while it cannot (state()): a mini-boss's bar on
## screen, or Отвергнутое silencing the versions. Stepping in then says why, once a stay.

signal started
signal finished(version: int)

enum State { READY, ACTIVE, SPENT, FIGHT, SILENT }

## Seconds the Wanderer stands in the circle before the trial begins.
const HOLD_TIME := 1.0
const STEP := NelvarPixelArt.PIXEL
const HINTS := {
	State.FIGHT: "Не сейчас: идёт бой",
	State.SILENT: "Версии молчат",
}
const RING_DIM := Color(0.6, 0.6, 0.62)
const HUM := preload("res://assets/audio/sfx/mark_hum.wav")
const WAKE := preload("res://assets/audio/sfx/mark_wake.wav")
const CLAIM := preload("res://assets/audio/sfx/mark_claim.wav")
const HUM_VOLUME := -12.0
## Heard this far: past the edge of the screen.
const HUM_REACH := 1500.0
## Each version's hum a little higher or lower (Air, Earth, Fire, Ice).
const HUM_PITCH := [1.12, 0.84, 1.0, 1.26]
## Seconds the circle flickers before guests come out of the light.
const EMERGE_WARN := 1.0
## Guests come out this far from the middle, on the side away from the Wanderer.
const EMERGE_OUT := 70.0

## Whose mark (NelvarMutation.Version).
@export var version := 0
## The circle's radius (world units).
@export var radius := 40.0
## The trial's zone round the mark and how long the Wanderer holds out in it.
@export var zone := 260.0
@export var trial_time := 30.0
## Seconds in the zone between the guests coming out of the light.
@export var emerge_every := 5.0

## The light over the mark: set_dim(dim: bool), set_active(on: bool), set_spent().
var look: Node2D
## The map (NelvarLocation), for say(); null in a scene that is no map. Untyped: the tests
## compile this before the autoloads NelvarLocation names exist.
var map: Node
## Brings the trial's wave (null: none, as in the tests).
var spawner: NelvarEnemySpawner
## The kinds of the version's reality its trial brings (NelvarGuestKinds.for_mark(): set at
## _ready from the map's reality, unless set before).
var guests: Array[NelvarEnemyKind] = []
var guests_set := false
var spent := false
var active := false
## Seconds of the trial still to hold out.
var time_left := 0.0
## A preview's (NelvarVisit.preview): silent and idle until release().
var held := false

var _held := 0.0
var _armed := true
var _hinted := false
var _inside_zone := false
var _pulse := 0.0
var _dim := false
var _hum: AudioStreamPlayer2D
## Seconds in the zone to the next guests out of the light.
var _emerge_left := 0.0


func _ready() -> void:
	z_index = -1
	time_left = trial_time
	if not guests_set:
		guests = NelvarGuestKinds.for_mark(version, NelvarGuestKinds.home_of(map))
	var loop := HUM.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	_hum = AudioStreamPlayer2D.new()
	_hum.stream = loop
	_hum.bus = &"SFX"
	_hum.volume_db = HUM_VOLUME
	_hum.pitch_scale = HUM_PITCH[clampi(version, 0, HUM_PITCH.size() - 1)]
	_hum.max_distance = HUM_REACH
	_hum.attenuation = 1.4
	add_child(_hum)
	if not spent and not held:
		_hum.play()


func _exit_tree() -> void:
	_unfocus()


## The preview became the map played: the mark works and is heard.
func release() -> void:
	if not held:
		return
	held = false
	if not spent and is_inside_tree():
		_hum.play()


func color() -> Color:
	return NelvarMutation.version_color(version)


## What the mark would do for `player` now.
func state(player: NelvarPlayer) -> State:
	if spent:
		return State.SPENT
	if active:
		return State.ACTIVE
	var director := _director(player)
	if director == null or not director.can_claim_turn(version):
		return State.SILENT
	if NelvarMiniBoss.any_bar_up(get_tree()):
		return State.FIGHT
	return State.READY


## The trial begins for `player`; false if the mark cannot now.
func begin(player: NelvarPlayer) -> bool:
	if state(player) != State.READY:
		return false
	active = true
	time_left = trial_time
	_emerge_left = emerge_every * 0.6
	_armed = false
	_held = 0.0
	NelvarOneShotSound.play(get_parent(), WAKE, global_position, -2.0, HUM_PITCH[version], 0.0)
	if look != null and look.has_method(&"set_active"):
		look.call(&"set_active", true)
	_say("След: %s. Держись рядом" % NelvarMutation.version_name(version))
	queue_redraw()
	started.emit()
	return true


## The trial held out: the next turn is the version's and the mark is spent. If the turn
## cannot be given now (Отвергнутое came meanwhile), the trial ends with nothing and the
## mark waits as it was.
func complete(player: NelvarPlayer) -> bool:
	if not active:
		return false
	active = false
	_unfocus()
	if look != null and look.has_method(&"set_active"):
		look.call(&"set_active", false)
	var director := _director(player)
	if director == null or not director.claim_turn(version):
		time_left = trial_time
		_say(HINTS[State.SILENT])
		queue_redraw()
		return false
	spent = true
	_hum.stop()
	NelvarOneShotSound.play(get_parent(), CLAIM, global_position, 0.0, HUM_PITCH[version], 0.0)
	NelvarPixelBurst.spawn(get_parent(), global_position, color(), 24)
	if look != null and look.has_method(&"set_spent"):
		look.call(&"set_spent")
	queue_redraw()
	finished.emit(version)
	return true


func _physics_process(delta: float) -> void:
	_pulse = fmod(_pulse + delta, TAU * 4.0)
	if held or spent:
		return
	var player := get_tree().get_first_node_in_group(&"player") as NelvarPlayer
	if player == null:
		_held = 0.0
		_unfocus()
		return
	if active:
		_trial(player, delta)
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
		begin(player)


## The trial's tick: the time runs only with the Wanderer in the zone, and the wave comes
## to the mark only then.
func _trial(player: NelvarPlayer, delta: float) -> void:
	_inside_zone = not player.is_dead() and player.global_position.distance_to(global_position) < zone
	if not _inside_zone:
		_unfocus()
		return
	var calling := spawner != null and is_instance_valid(spawner)
	if calling:
		spawner.set_focus(global_position, guests)
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		complete(player)
		return
	if guests.is_empty():
		return
	_emerge_left -= delta
	if _emerge_left <= 0.0:
		_emerge_left = emerge_every
		if calling:
			var away := player.global_position.direction_to(global_position)
			if away == Vector2.ZERO:
				away = Vector2.DOWN
			# Away from the Wanderer, else to a side, where there is floor (not a trunk).
			for turn: float in [0.0, PI * 0.5, -PI * 0.5, PI]:
				if not spawner.spawn_guests_at(global_position + away.rotated(turn) * EMERGE_OUT).is_empty():
					break


## The circle flickers: guests come out of the light within EMERGE_WARN.
func emerging() -> bool:
	return active and _inside_zone and not guests.is_empty() and _emerge_left <= EMERGE_WARN


func _unfocus() -> void:
	if spawner != null and is_instance_valid(spawner):
		spawner.clear_focus()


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
	# Texel by texel, dear to draw: only where it may be seen (the trial's zone too).
	if not spent and not _dim \
			and NelvarViewRect.sees(get_viewport(), global_position, maxf(radius, zone if active else 0.0)):
		queue_redraw()


## The circle as a ring of art pixels on the ground over a faint disc, in the version's
## colour while it may start, grey when not, faint once spent; the hold fills it round from
## the top in white. In the trial the zone's edge is a dotted ring that fills round as the
## time runs down, and beats quicker while the Wanderer is out of it.
func _draw() -> void:
	var tint := RING_DIM if _dim or spent else color()
	var breath := 0.5 + 0.5 * sin(_pulse * 1.5)
	var strength := 0.3 if spent else (0.65 if _dim else 0.85 + 0.15 * breath)
	var cell := Vector2.ONE * STEP
	var reach := int(radius / STEP)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			if Vector2(x, y).length() * STEP < radius - STEP * 1.5:
				draw_rect(Rect2(Vector2(x, y) * STEP - cell * 0.5, cell), Color(tint, strength * (0.12 + 0.08 * breath)))
	var cells := int(TAU * radius / STEP)
	var lit := _held / HOLD_TIME if not active else 1.0
	for i in cells:
		var angle := TAU * i / cells - PI * 0.5
		var shade := Color.WHITE if float(i) / cells < lit else tint
		var at := (Vector2.from_angle(angle) * radius / STEP).round() * STEP
		draw_rect(Rect2(at - cell * 0.5, cell), Color(shade, strength))
		if not spent:
			var inner := (Vector2.from_angle(angle) * (radius - STEP) / STEP).round() * STEP
			draw_rect(Rect2(inner - cell * 0.5, cell), Color(shade, strength * 0.5))
	if not active:
		return
	if emerging():
		# The other reality pushes through: the disc flashes white and the version's colour.
		var flash := 0.5 + 0.5 * sin(_pulse * 28.0)
		for y in range(-reach, reach + 1):
			for x in range(-reach, reach + 1):
				if Vector2(x, y).length() * STEP < radius - STEP:
					draw_rect(Rect2(Vector2(x, y) * STEP - cell * 0.5, cell),
						Color(tint.lerp(Color.WHITE, flash), 0.25 + 0.35 * flash))
	var done := 1.0 - time_left / maxf(trial_time, 0.001)
	var beat := 0.5 + 0.5 * sin(_pulse * (9.0 if not _inside_zone else 3.0))
	var edge := int(TAU * zone / STEP)
	for i in edge:
		var filled := float(i) / edge < done
		if not filled and i % 3 != 0:
			continue
		var angle := TAU * i / edge - PI * 0.5
		var at := (Vector2.from_angle(angle) * zone / STEP).round() * STEP
		var alpha := 0.85 if filled else 0.35 + 0.35 * beat
		draw_rect(Rect2(at - cell * 0.5, cell), Color(Color.WHITE if filled else tint, alpha))
