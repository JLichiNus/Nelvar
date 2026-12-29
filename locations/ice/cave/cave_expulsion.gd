class_name NelvarCaveExpulsion
extends NelvarExpulsion
## The ice cave drops the Wanderer (NelvarExpulsion, GDD §1.2): the ice splits under them,
## wherever they stand, and they fall down a crevasse.
##
## While the reality tears the cave groans, crumbs of ice come down from the roof, and cracks run
## over the floor toward the Wanderer with the Void's light in them (NelvarIceFissure), each
## stopping nearer. Only signs: nothing hurts, nothing falls in.
##
## throw_out(), by its own clock (_fall()):
## - the split (SPLIT): one crack races through under their feet from edge to edge of the
##   screen, the ice round them breaks up;
## - the fall: the crack bursts open, the floor parts (crevasse_floor.gdshader) and rushes out
##   past the screen's edges as the eye follows them down between two walls of blue ice
##   (crevasse.gdshader), blocks of ice falling with them (NelvarCrevasseShards). The Void's
##   veins come out in the walls, the dark below turns violet, and the Void's cracks open over
##   that; the fall goes on under them.
##
## The picture is on a screen layer over the map's: the floor is the screen itself, moved; the
## crevasse a view of one fragment per art pixel; the Wanderer a copy of their body. Once the
## floor is out of sight the map is not drawn. So little is changed outside: the Wanderer
## hidden, the map hidden and its hazards still, the camera's shake while the floor is seen.

const CREVASSE_SHADER := preload("res://locations/ice/cave/crevasse.gdshader")
const FLOOR_SHADER := preload("res://locations/ice/cave/crevasse_floor.gdshader")
const GROAN := preload("res://assets/audio/sfx/rejection_crevasse_groan.wav")
const SPLITTING := preload("res://assets/audio/sfx/rejection_crevasse_split.wav")
const FALLING := preload("res://assets/audio/sfx/rejection_crevasse_fall.wav")
const CRACK := preload("res://assets/audio/sfx/beast_crack.tres")
## Not GameSettings: the tests compile this before the autoloads exist.
const Settings := preload("res://core/game_settings.gd")
const STEP := NelvarIceData.PIXEL

## Cracks over the rupture; the n-th runs at progress (n / FISSURES) ^ PACE.
const FISSURES := 10
const PACE := 0.7
## How far from the Wanderer they start at most, across and up the screen, and at least; how far
## from them the first and the last one stop. World units.
const START := Vector2(560.0, 330.0)
const SHORTEST := 90.0
const STOP := Vector2(150.0, 56.0)
const TRIES := 10
## Two cracks come from ways at least this far apart, if there is room, radians.
const APART := 0.4
## Seconds a crack takes to run.
const RUN_TIME := 0.8
## Crumbs of ice a second at the rupture's start and end, how high they come from and how fast.
const CRUMBS := Vector2(5.0, 46.0)
const CRUMB_HEIGHT := 420.0
const CRUMB_FALL := 1100.0

## throw_out() in real seconds: the crack runs through, then the fall.
const SPLIT := 0.55
const FALL := 1.85
## Of the split: the crack has reached the screen's edges.
const ACROSS := 0.3
## The crevasse's half-width at the Wanderer while it is a crack, and open; how long it opens.
const CRACK_GAP := 1.2
const GAP := 27.0
const OPEN_TIME := 0.2
## How high the eye is over the Wanderer, art pixels; how it looks down at first (see
## crevasse.gdshader) and how long it takes to look straight down.
const HEIGHT := 100.0
const TILT := 0.5
const LEVEL_TIME := 0.7
## The fall, art pixels a second: faster and faster, up to a point.
const PULL := 1300.0
const SPEED := 380.0
## Its slope is at most this far off the screen's width, radians.
const SLOPE := Vector2(0.2, 0.5)
## The tumbling, turns a second: at first, and later. It goes by whole steps of a turn.
const SPIN := Vector2(1.1, 0.16)
const SPIN_STEPS := 16
const BURST_SHAKE := 6.0
const FLASH_TIME := 0.14
## Art pixels the picture reaches past the screen, for the shake.
const MARGIN := 10

const ICE := Color8(222, 242, 250)
const PALE := Color8(140, 190, 222)
const DUSK := Color8(56, 94, 144)
const VOID_SPARK := Color(0.72, 0.56, 1.0)

var fissures: Array[NelvarIceFissure] = []

var _data: NelvarCaveData
var _rng: RandomNumberGenerator
var _signs: NelvarRuptureSigns
var _sparks: NelvarSparks
## What the cracks throw their light on: over the cave's dusk, lying on the world.
var _light: CanvasLayer
var _opened := 0
var _time := 0.0
## The crumbs in the air: where each will land (xy) and how high it still is (z).
var _crumbs := PackedVector3Array()
var _crumbs_due := 0.0

var _thrown := false
## Real seconds of throw_out(), and since the ice burst (negative before it).
var _at := 0.0
var _air := -SPLIT
var _burst := false
## The floor is out of sight, the map hidden.
var _is_inside := false
## How far they have fallen and how fast, art pixels.
var _drop := 0.0
var _speed := 0.0
var _axis := Vector2.RIGHT
## The canvas as the camera saw it at first, and the screen: the picture lies on that.
var _canvas := Transform2D.IDENTITY
var _screen := Vector2.ZERO
## Screen units per art pixel.
var _art := 4.0
var _floor: ColorRect
var _floor_material: ShaderMaterial
var _crevasse: ShaderMaterial
var _shards: NelvarCrevasseShards
## What lies on the map as it was at first: the crevasse, the Wanderer, the spray.
var _under: Node2D
var _flash: ColorRect
var _spray: NelvarSparks
var _flyer: NelvarThrownBody
var _turned := 0.0


func _ready() -> void:
	name = "Crevasse"
	# After the camera has moved this frame, before the map's backdrops follow it (100).
	process_priority = 50
	_data = rejection.map.get(&"data")
	var visit: NelvarVisit = rejection.map.get(&"visit")
	_rng = visit.rng("crevasse") if visit != null else RandomNumberGenerator.new()
	_signs = NelvarRuptureSigns.new()
	_signs.setup(rejection, GROAN)
	add_child(_signs)
	_light = CanvasLayer.new()
	_light.name = "FissureLight"
	_light.layer = 1
	_light.follow_viewport_enabled = true
	add_child(_light)
	_sparks = NelvarSparks.new()
	_sparks.name = "Sparks"
	_sparks.z_index = 27
	add_child(_sparks)
	# The crumbs (_draw()) over whoever they fall past.
	z_index = 26


## Freed at any moment (healed, the change failed): the map and the Wanderer are seen, the
## camera is back, the ice gives again.
func _exit_tree() -> void:
	show_parts()
	var player := rejection.player
	if not _thrown or not is_instance_valid(player):
		return
	rejection.map.set_physics_process(true)
	player.visible = true
	if player.is_inside_tree():
		player.camera.offset = Vector2.ZERO


## Not on their way down already: over a chasm, a crevasse or the water, for the moment that
## holds.
func can_throw() -> bool:
	return super() and _data != null \
		and _data.fall_kind(rejection.player.global_position) == NelvarIceData.Fall.NONE


func _process(delta: float) -> void:
	var player := rejection.player
	if _data == null or not is_instance_valid(player):
		return
	var real := delta / maxf(Engine.time_scale, 0.001) if _thrown else delta
	_time += real
	var progress := rejection.rupture_progress()
	if _thrown:
		_fall(real)
		if _is_inside:
			return
	else:
		while _opened < FISSURES and progress >= pow(float(_opened) / FISSURES, PACE):
			_open(player.global_position, float(_opened) / (FISSURES - 1))
			_opened += 1
	for fissure in fissures:
		_run(fissure, real, progress)
	_crumble(real, progress)


# --- While the reality tears ---------------------------------------------------------

func _run(fissure: NelvarIceFissure, real: float, progress: float) -> void:
	fissure.time = _time
	fissure.glow = 0.4 + 0.35 * progress + 0.25 * _signs.pulse
	if fissure.reach < 1.0:
		fissure.reach = minf(fissure.reach + real / RUN_TIME, 1.0)
		var tip := fissure.tip()
		for i in 2:
			_sparks.emit(tip, Vector2(randf_range(-70.0, 70.0), -randf_range(30.0, 150.0)), ICE if randf() < 0.6 else PALE,
				randf_range(0.25, 0.5), Color(PALE, 0.0), Vector2.ONE, 420.0)
	if randf() < real * (1.5 + progress * 5.0):
		_sparks.emit(fissure.mouth(), Vector2(randf_range(-6.0, 6.0), -randf_range(25.0, 70.0)), VOID_SPARK,
			randf_range(0.8, 1.5), Color(VOID_SPARK, 0.0), Vector2(1.0, 2.0))


## The next crack, toward `goal` from as far as the floor goes, `late` 0..1: later ones stop
## nearer. None if there is no room for it: the cave groans all the same.
func _open(goal: Vector2, late: float) -> void:
	var stop := lerpf(STOP.x, STOP.y, late)
	var best := Vector2.INF
	var best_way := Vector2.ZERO
	var best_score := -INF
	for i in TRIES:
		var angle := _rng.randf() * TAU
		var way := Vector2.from_angle(angle)
		var far := _floor_along(goal, way, 1.0 / (way / START).length() * _rng.randf_range(0.75, 1.0))
		if far < stop + SHORTEST:
			continue
		# Long ones, from a side none has come from yet.
		var score := far / START.x
		for fissure in fissures:
			if absf(angle_difference((fissure.from - goal).angle(), angle)) < APART:
				score -= 1.0
		if score > best_score:
			best_score = score
			best = goal + way * far
			best_way = way
	if best == Vector2.INF:
		return
	# On whole art pixels it could start in the wall.
	while not is_floor(_data, (best / STEP).floor() * STEP) and best.distance_to(goal) > stop + SHORTEST * 0.5:
		best -= best_way * STEP
	var fissure := NelvarIceFissure.new()
	fissure.setup(best, goal + best_way * stop, _rng)
	fissure.z_index = -30
	fissure.reach = 0.0
	add_child(fissure)
	_light.add_child(fissure.light)
	fissures.append(fissure)
	_signs.kick()
	_sparks.burst(best, 14, Vector2(50.0, 170.0), ICE, Vector2(0.3, 0.6), Color(PALE, 0.0), 420.0, Vector2.UP, 1.1)
	play(CRACK, -7.0)


## How far the floor goes from `from` along `way`, `most` at most: to a wall, a drop, the water.
func _floor_along(from: Vector2, way: Vector2, most: float) -> float:
	var far := 0.0
	while far + STEP * 2.0 <= most and is_floor(_data, from + way * (far + STEP * 2.0)):
		far += STEP * 2.0
	return far


## Floor that cracks: not the walls, nor what one falls into.
static func is_floor(data: NelvarCaveData, point: Vector2) -> bool:
	return data.wall_depth(point) < 0.0 and data.fall_kind(point) == NelvarIceData.Fall.NONE


## Crumbs of ice off the roof, more and more of them; none big enough for an Icicler's icicle.
func _crumble(real: float, progress: float) -> void:
	if not _thrown:
		_crumbs_due += real * lerpf(CRUMBS.x, CRUMBS.y, progress * progress)
	var view := NelvarViewRect.of(get_viewport())
	while _crumbs_due >= 1.0:
		_crumbs_due -= 1.0
		var at := view.position + Vector2(randf(), randf()) * view.size
		if is_floor(_data, at):
			_crumbs.append(Vector3(at.x, at.y, CRUMB_HEIGHT * randf_range(0.8, 1.2)))
	for i in range(_crumbs.size() - 1, -1, -1):
		_crumbs[i].z -= CRUMB_FALL * real
		if _crumbs[i].z <= 0.0:
			var at := Vector2(_crumbs[i].x, _crumbs[i].y)
			for k in 2:
				_sparks.emit(at, Vector2(randf_range(-45.0, 45.0), -randf_range(20.0, 70.0)), PALE, randf_range(0.15, 0.35),
					Color(PALE, 0.0), Vector2.ONE, 400.0)
			_crumbs.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for crumb in _crumbs:
		var at := (Vector2(crumb.x, crumb.y) / STEP).floor() * STEP
		draw_rect(Rect2(at, Vector2(STEP, STEP)), Color(0.04, 0.07, 0.16, 0.5 * (1.0 - crumb.z / CRUMB_HEIGHT * 0.8)))
		draw_rect(Rect2(at - Vector2(0.0, floorf(crumb.z / STEP) * STEP), Vector2(STEP, STEP * 2.0)), ICE)


# --- The fall ------------------------------------------------------------------------

func throw_out() -> void:
	var player := rejection.player
	_thrown = true
	# The ice under a standing Wanderer would give by itself meanwhile and take them away.
	rejection.map.set_physics_process(false)
	_sparks.real_time = true
	player.camera.offset = Vector2.ZERO
	_canvas = get_viewport().get_canvas_transform()
	_screen = get_viewport().get_visible_rect().size
	_art = STEP * _canvas.get_scale().x
	_make_picture(player)
	play(SPLITTING, 0.0)
	var tween := real_tween(self)
	tween.tween_property(self, "_at", SPLIT + FALL, SPLIT + FALL)
	await tween.finished


## The screen layer: the floor, the crevasse, the Wanderer's copy, the spray, the flash.
func _make_picture(player: NelvarPlayer) -> void:
	var layer := CanvasLayer.new()
	layer.name = "Fall"
	layer.layer = NelvarRuptureSigns.VIGNETTE_LAYER
	add_child(layer)

	_floor = ColorRect.new()
	_floor.name = "Floor"
	_floor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_floor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_floor_material = ShaderMaterial.new()
	_floor_material.shader = FLOOR_SHADER
	_floor.material = _floor_material
	_floor_material.set_shader_parameter(&"screen", _screen)
	_floor_material.set_shader_parameter(&"art", _art)
	layer.add_child(_floor)

	_under = Node2D.new()
	layer.add_child(_under)
	var foot := (player.global_position / STEP).floor()
	var base := (_canvas.affine_inverse() * Vector2.ZERO / STEP).floor() - Vector2.ONE * MARGIN
	var pixels := Vector2i((_screen / _art).ceil()) + Vector2i.ONE * (MARGIN * 2 + 1)
	var view := art_view("Walls", pixels, false)
	_crevasse = backdrop(view, CREVASSE_SHADER)
	_crevasse.set_shader_parameter(&"size", Vector2(pixels))
	_crevasse.set_shader_parameter(&"center", foot - base)
	_crevasse.set_shader_parameter(&"height", HEIGHT)
	_shards = NelvarCrevasseShards.new()
	_shards.position = foot - base
	view.add_child(_shards)
	var walls := shown(view, _art)
	walls.position = _canvas * (base * STEP)
	_under.add_child(walls)

	_axis = Vector2.from_angle(_rng.randf_range(SLOPE.x, SLOPE.y) * (1.0 if _rng.randf() < 0.5 else -1.0))
	var salt := _rng.randf_range(0.0, 500.0)
	for made: ShaderMaterial in [_crevasse, _floor_material]:
		made.set_shader_parameter(&"axis", _axis)
		made.set_shader_parameter(&"across", _axis.orthogonal() * signf(_axis.orthogonal().y))
		made.set_shader_parameter(&"salt", salt)

	var on_map := Node2D.new()
	on_map.transform = _canvas
	_under.add_child(on_map)
	_flyer = NelvarThrownBody.of(player)
	on_map.add_child(_flyer)
	_spray = NelvarSparks.new()
	_spray.name = "Spray"
	_spray.real_time = true
	on_map.add_child(_spray)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(ICE, 0.0)
	layer.add_child(_flash)


## The throw, every frame from its start on; under the Void's cracks it goes on falling.
func _fall(real: float) -> void:
	_air = _at - SPLIT
	var shake := 1.0 + 1.6 * _at / SPLIT
	var gap := CRACK_GAP * smoothstep(0.0, ACROSS, _at)
	if _air >= 0.0:
		if not _burst:
			_break_open()
		_speed = minf(_speed + PULL * real, SPEED)
		_drop += _speed * real
		gap = lerpf(CRACK_GAP, GAP, ease(minf(_air / OPEN_TIME, 1.0), 0.45))
		shake = BURST_SHAKE * maxf(1.0 - _air / 0.7, 0.0) + 0.6
		_tumble(real)
		_shards.advance(real)
		_blow_past(real)
	_flash.color.a = 0.55 * Settings.flash_scale() * clampf(1.0 - _air / FLASH_TIME, 0.0, 1.0) if _burst else 0.0
	var tilt := TILT * (1.0 - smoothstep(0.0, LEVEL_TIME, _air))
	var run := 330.0 * ease(minf(_at / ACROSS, 1.0), 1.4)
	for made: ShaderMaterial in [_crevasse, _floor_material]:
		made.set_shader_parameter(&"gap", gap)
		made.set_shader_parameter(&"run", run)
	_crevasse.set_shader_parameter(&"drop", _drop)
	_crevasse.set_shader_parameter(&"tilt", tilt)
	_crevasse.set_shader_parameter(&"time", _time)
	_crevasse.set_shader_parameter(&"shatter", clampf((_at - 0.12) / (SPLIT - 0.12), 0.0, 1.0))
	_crevasse.set_shader_parameter(&"veins", smoothstep(0.25, FALL, _air))
	_crevasse.set_shader_parameter(&"deep", smoothstep(FALL * 0.4, FALL, _air))
	_place(shake)
	if _is_inside:
		return
	var left := HEIGHT - _drop
	if left <= HEIGHT * 0.06:
		_go_inside()
		return
	_floor_material.set_shader_parameter(&"zoom", HEIGHT / left)
	_floor_material.set_shader_parameter(&"rise", tilt * _drop)
	_floor_material.set_shader_parameter(&"dark", 0.6 * _drop / HEIGHT)


## The crack bursts open under them.
func _break_open() -> void:
	_burst = true
	_flyer.drop_shadow()
	_shards.burst(_axis, GAP)
	play(FALLING, -2.0)
	for i in 90:
		var along := randf_range(-1.0, 1.0)
		var at := _flyer.feet + _axis * along * 560.0
		var color: Color = [ICE, PALE, DUSK].pick_random()
		_spray.emit(at, Vector2(randf_range(-150.0, 150.0), -randf_range(120.0, 620.0)), color, randf_range(0.35, 0.8), color,
			Vector2.ONE * randi_range(1, 3), 1300.0)
	for i in 24:
		_spray.emit(_flyer.feet + _axis * randf_range(-1.0, 1.0) * 480.0, Vector2(0.0, -randf_range(120.0, 420.0)), VOID_SPARK,
			randf_range(0.5, 0.9), Color(VOID_SPARK, 0.0), Vector2(1.0, 3.0))


## The Wanderer falling: away from the eye at first, till it catches up, tumbling ever slower,
## the light going blue, then violet.
func _tumble(real: float) -> void:
	var calm := smoothstep(0.1, FALL, _air)
	_turned += real * TAU * lerpf(SPIN.x, SPIN.y, calm)
	var dip := smoothstep(0.0, 0.18, _air) * (1.0 - smoothstep(0.25, 0.9, _air))
	var sway := Vector2(sin(_time * 2.1) * 12.0, cos(_time * 1.6) * 8.0) * calm
	# Out over the middle of the crevasse, where it is dark behind them.
	var middle := (_flyer.feet - _flyer.stood) * smoothstep(0.0, 0.35, _air)
	_flyer.position = _flyer.stood + ((middle + sway + Vector2(0.0, 30.0 * dip)) / STEP).round() * STEP
	_flyer.rotation = roundf(_turned / TAU * SPIN_STEPS) * TAU / SPIN_STEPS
	_flyer.scale = Vector2.ONE * (1.0 - 0.2 * dip + 0.15 * calm)
	_flyer.modulate = Color.WHITE.lerp(Color(0.86, 0.94, 1.1), smoothstep(0.0, 0.5, _air)) \
		.lerp(Color(1.0, 0.9, 1.15), smoothstep(FALL * 0.5, FALL, _air))


## Chips and dust of ice left behind: they fly out past the eye, along the walls.
func _blow_past(real: float) -> void:
	var rate := 130.0 * _speed / SPEED
	for i in int(rate * real + randf()):
		var way := Vector2.from_angle(randf() * TAU)
		var from := way * randf_range(40.0, 260.0)
		_spray.emit(_flyer.stood + from, way * (180.0 + from.length() * 4.0), VOID_SPARK if randf() < 0.25 else (ICE if randf() < 0.5 else PALE),
			randf_range(0.2, 0.45), Color(DUSK, 0.0), Vector2.ONE * (2.0 if randf() < 0.2 else 1.0))


## The picture on the map, jumping by up to `shake` art pixels. While the floor is seen the
## camera shakes, and the picture with it.
func _place(shake: float) -> void:
	shake *= Settings.camera_shake_scale()
	var jump := Vector2(roundf(randf_range(-shake, shake)), roundf(randf_range(-shake, shake))) * STEP
	rejection.player.camera.offset = Vector2.ZERO if _is_inside else jump
	var canvas := get_viewport().get_canvas_transform()
	var moved := canvas * _canvas.affine_inverse()
	if _is_inside:
		moved = Transform2D(0.0, -jump * _canvas.get_scale()) * moved
	_under.transform = moved
	_floor_material.set_shader_parameter(&"feet", canvas * ((_flyer.feet / STEP).floor() * STEP))


## The floor is past the screen's edges: neither it nor the map need be drawn.
func _go_inside() -> void:
	_is_inside = true
	rejection.player.camera.offset = Vector2.ZERO
	_floor.visible = false
	for sea: StringName in [&"abyss", &"ground", &"shade", &"shine"]:
		hide_part(rejection.map.get(sea), &"covered", true)
	for part: StringName in [&"depths", &"world_layer", &"actors", &"skylights", &"geysers", &"steam"]:
		hide_part(rejection.map.get(part), &"visible", false)
	_light.visible = false
	_sparks.visible = false
	for fissure in fissures:
		fissure.visible = false
	_crumbs.clear()
	queue_redraw()
