class_name NelvarIceHazards
extends RefCounted
## The hazards of the ice maps (the cave: NelvarCaveMain)
## (NelvarCaveMain). A step over a fall — a crevasse, an open hole or open water, the
## cave's chasms — holds for a moment (COYOTE_TIME: narrow ones are crossed at a run,
## wide ones by flight), then the player drops and comes back where they last stood
## safely, hurt; the first fall of each kind says what to do. Thin ice holds a walking
## or running player, not a standing or creeping one (slower than SLOW_SPEED): a moment
## that slow cracks it, the crack breaks into a hole of open water unless the player gets
## away or speeds up, and the hole freezes over again. Hoppers blown into a fall die; a
## hopper landing on snow leaves a dent, on thin ice a crack that holds (it breaks at once
## under the player only if they are slow on it), and on a crack that held it breaks
## through and drowns.
##
## The map's data (NelvarIceData or a map built on it) says what lies where:
## fall_kind(point, margin), is_safe_spot(point), ice_at(point), grip_at(point).

const Fall = NelvarIceData.Fall
const COYOTE_TIME := 0.09
const FALL_TIME := 0.6
const FALL_DAMAGE := 12.0
const CREVASSE_TINT := Color(0.16, 0.26, 0.62, 0.0)
const WATER_TINT := Color(0.2, 0.72, 0.78, 0.0)
const CHASM_TINT := Color(0.06, 0.1, 0.3, 0.0)
## Slower than this (pixels a second, measured from how far the player really moved)
## counts as standing or creeping: only then does the ice give. A walk is 300, a run 450.
const SLOW_SPEED := 150.0
## Thin ice: being slow on it this long cracks it; the crack breaks after CRACK_TIME
## unless the player gets further than CRACK_REACH from it or speeds up (then it holds
## for CRACK_LINGER, and a slow step on it breaks it at once).
const HOLD_TIME := 0.35
const CRACK_TIME := 0.8
const CRACK_REACH := 40.0
const CRACK_LINGER := 10.0
const HOLE_RADIUS := 40.0
## Seconds for a hole to freeze over again (open water, slush, thin ice).
const FREEZE_TIME := 25.0
const MAX_CRACKS := 8
const MAX_HOLES := 16
const HINT_WIDE := "Слишком широко. Разбегись (Ctrl) или взлети (Shift)"
const HINT_THIN := "Тонкий лёд: иди или беги, не стой и не замедляйся"


## A crack spreading under the player on thin ice, or one that held.
class Crack:
	var center := Vector2.ZERO
	var age := 0.0
	var held := false
	var held_time := 0.0


## The player fell (`kind`: NelvarIceData.Fall); the map updates its status line.
signal fell(kind: int)

var data: NelvarIceData
var player: NelvarPlayer
## Where the puffs go and whose say() shows the hints.
var host: NelvarLocation
## Hoppers landing on snow leave dents here (optional).
var marks: NelvarSnowMarks
## Falls into crevasses (and chasms), plunges into water, cracks and holes so far.
var falls := 0
var plunges := 0
var cracks_made := 0
var holes_broken := 0
var cracks: Array[Crack] = []
## The falls themselves: the coyote time, the drop, the way back, the hints.
var guard: NelvarFallGuard
## True from a fall until the player is back on their feet.
var falling: bool:
	get:
		return guard.falling
## The hint after the first fall of each kind (none for kinds left out).
var hints := {Fall.CREVASSE: HINT_WIDE, Fall.WATER: HINT_THIN}
## Shown after the next fall instead of the usual hint (the cave's melting ice says why).
var next_hint := ""

## How fast the player really moved this physics frame (measure_speed()).
var speed := INF

var _last_point := Vector2.INF
var _slow_time := 0.0
## Enemies in the air last frame (a hopper's landing leaves a dent).
var _airborne_enemies := {}


func _init(map_data: NelvarIceData, the_player: NelvarPlayer, the_host: NelvarLocation, snow_marks: NelvarSnowMarks = null) -> void:
	data = map_data
	player = the_player
	host = the_host
	marks = snow_marks
	guard = NelvarFallGuard.new(host, player, COYOTE_TIME, FALL_TIME)
	guard.safe_position = data.spawn_position


## How fast the player really moved since the last physics frame. Call it first, before
## update_cracks() and step(); a jump (a teleport, the way back after a fall) counts as fast.
func measure_speed(delta: float) -> void:
	var point := player.global_position
	speed = point.distance_to(_last_point) / delta if _last_point.is_finite() and delta > 0.0 else INF
	_last_point = point


## Standing or creeping (slower than SLOW_SPEED) on the ground: the ice gives only then.
func is_slow() -> bool:
	return speed < SLOW_SPEED and not player.is_airborne() and not guard.falling


## The player's ground this physics frame: falls, thin ice, the safe spot. Call it after
## measure_speed(), update_holes(), update_cracks() and enemies().
func step(delta: float) -> void:
	if guard.is_down():
		return
	var point := player.global_position
	if player.is_airborne():
		# The flight passes over everything and leaves the ice alone.
		player.traction = 1.0
		guard.update(delta, true, false)
		_slow_time = 0.0
		return
	var surface := data.ice_at(point)
	player.traction = NelvarIceData.grip_of(surface)
	var kind := data.fall_kind(point)
	var ground := kind == Fall.NONE
	if ground:
		_thin_ice(point, surface, delta)
	if guard.update(delta, ground, ground and data.is_safe_spot(point)):
		fall(kind)


## The player goes down (into a crack, the water or a chasm) and comes back on the
## ground they last stood on safely, hurt. The first fall of a kind says what to do.
func fall(kind: int) -> void:
	if kind == Fall.WATER:
		plunges += 1
		splash(player.global_position, 18)
	else:
		falls += 1
	var tint := WATER_TINT if kind == Fall.WATER else (CHASM_TINT if kind == Fall.CHASM else CREVASSE_TINT)
	var hint: String = next_hint if not next_hint.is_empty() else hints.get(kind, "")
	next_hint = ""
	fell.emit(kind)
	if await guard.fall(tint, FALL_DAMAGE, hint):
		_slow_time = 0.0


## Thin ice holds a walking or running player, not a slow one: a moment that slow cracks
## it; a crack that held breaks at once under a slow step, a quick one passes over it.
func _thin_ice(point: Vector2, surface: int, delta: float) -> void:
	if surface != NelvarIceData.Surface.THIN or not is_slow():
		_slow_time = 0.0
		return
	for crack in cracks:
		if crack.held and point.distance_to(crack.center) < CRACK_REACH * 0.8:
			_break(crack)
			return
	_slow_time += delta
	if _slow_time < HOLD_TIME:
		return
	for crack in cracks:
		if crack.center.distance_to(point) < CRACK_REACH:
			return
	if cracks.size() >= MAX_CRACKS:
		cracks.remove_at(0)
	var crack := Crack.new()
	crack.center = point
	cracks.append(crack)
	cracks_made += 1
	_slow_time = 0.0


## Spreading cracks break under a player who stays slow on them, or hold once they get
## away, speed up or take off; held ones fade.
func update_cracks(delta: float) -> void:
	for crack in cracks.duplicate():
		if crack.held:
			crack.held_time += delta
			if crack.held_time > CRACK_LINGER:
				cracks.erase(crack)
			continue
		crack.age += delta
		var away := player.global_position.distance_to(crack.center) > CRACK_REACH
		if away or not is_slow() or player.is_falling():
			crack.held = true
			continue
		if crack.age >= CRACK_TIME:
			_break(crack)


## The ice gives: a hole of open water where the crack was.
func _break(crack: Crack) -> void:
	cracks.erase(crack)
	break_at(crack.center)


## A hole of open water breaks open at `point`.
func break_at(point: Vector2, radius: float = HOLE_RADIUS) -> void:
	if data.holes.size() >= MAX_HOLES:
		data.holes.remove_at(0)
	var hole := NelvarIceData.Hole.new()
	hole.center = point
	hole.radius = radius
	data.holes.append(hole)
	holes_broken += 1
	splash(point, 14)


## Holes freeze over: open water, slush, thin ice, then gone into the patch again.
func update_holes(delta: float) -> void:
	for hole in data.holes.duplicate():
		hole.freeze += delta / FREEZE_TIME
		if hole.freeze >= 1.0:
			data.holes.erase(hole)


## Hoppers blown into a crack or a chasm fall, into the water drown; a hopper landing on
## snow leaves a dent, a rolling ball a track.
func enemies() -> void:
	var seen := {}
	var rollers := []
	for node in host.get_tree().get_nodes_in_group(&"enemies"):
		var enemy := node as NelvarEnemy
		if enemy == null:
			continue
		var id := enemy.get_instance_id()
		var airborne := enemy.is_airborne()
		seen[id] = airborne
		var track := enemy.roll_track()
		if track > 0.0 and not airborne:
			rollers.append([id, enemy.global_position, track])
		if airborne:
			continue
		if _airborne_enemies.get(id, false):
			if marks != null:
				marks.stamp_dent(enemy.global_position)
			_landed(enemy.global_position)
		var kind := data.fall_at(enemy.global_position)
		if kind == Fall.WATER:
			splash(enemy.global_position, 14)
			enemy.fall()
		elif kind != Fall.NONE:
			puff(enemy.global_position, Color(0.86, 0.92, 1.0), 12)
			enemy.fall()
	_airborne_enemies = seen
	if marks != null:
		marks.track_rollers(rollers)


## A landing on thin ice cracks it (a crack that already holds, as if the player had got
## away); on a crack that held, the ice breaks under it.
func _landed(point: Vector2) -> void:
	if data.ice_at(point) != NelvarIceData.Surface.THIN:
		return
	for crack in cracks:
		if crack.held and point.distance_to(crack.center) < CRACK_REACH * 0.8:
			_break(crack)
			return
	for crack in cracks:
		if crack.center.distance_to(point) < CRACK_REACH:
			return
	if cracks.size() >= MAX_CRACKS:
		cracks.remove_at(0)
	var crack := Crack.new()
	crack.center = point
	crack.held = true
	cracks.append(crack)
	cracks_made += 1


## Snow thrown up (a hopper falling into a crevasse).
func puff(point: Vector2, color: Color, count: int) -> void:
	NelvarPixelBurst.spawn(host, point, color, count, Vector2(60.0, 160.0))


## Water and shards of ice thrown up where the ice breaks or someone goes in.
func splash(point: Vector2, count: int) -> void:
	puff(point, Color(0.62, 0.86, 0.92), count)
	puff(point, Color(0.95, 0.98, 1.0), count / 2)
