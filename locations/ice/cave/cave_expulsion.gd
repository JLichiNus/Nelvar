class_name NelvarCaveExpulsion
extends NelvarExpulsion
## The ice cave freezes the Wanderer (NelvarExpulsion, GDD §1.2): a crystal of ice as tall as the
## walls grows round them, wherever they stand, seals them in, and breaks, the cave with it.
##
## While the reality tears the cave groans, crumbs of ice come down from the roof, and cracks run
## over the floor toward the Wanderer with the Void's light in them (NelvarIceFissure), each
## stopping nearer. Only signs: nothing hurts, nothing falls in.
##
## throw_out(), by its own clock (_freeze()):
## - the growth (GROW): rime spreads over all that is seen (crystal_floor.gdshader), crystals
##   shoot up round them, the great one closes over them and lifts them off the floor
##   (crystal.gdshader);
## - the hush (HUSH): nothing moves, a glint passes over the ice;
## - the cracks (CRACK): in JOLTS jolts the Void's light cracks the crystal from the Wanderer
##   out, then the floor;
## - the break (BREAK): the crystal flies to pieces (NelvarCrystalShards), the frozen cave breaks
##   into plates that sink into the Void, and the Void's cracks open over that, the Wanderer
##   hanging there under them.
##
## The picture is on a screen layer over the map's: the floor is the screen itself, rimed; the
## crystals two views of one fragment per art pixel, the Wanderer, a copy of their body, between
## them. Once the floor is gone the map is not drawn. So little is changed outside: the Wanderer
## hidden, the map hidden and its hazards still, the camera's shake while the floor is seen.

const CRYSTAL_SHADER := preload("res://locations/ice/cave/crystal.gdshader")
const FLOOR_SHADER := preload("res://locations/ice/cave/crystal_floor.gdshader")
const PLATES_SHADER := preload("res://locations/ice/cave/crystal_plates.gdshader")
const GROAN := preload("res://assets/audio/sfx/rejection_crevasse_groan.wav")
const GROWING := preload("res://assets/audio/sfx/rejection_crystal_grow.wav")
const BREAKING := preload("res://assets/audio/sfx/rejection_crystal_break.wav")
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

## throw_out() in real seconds.
const GROW := 0.9
const HUSH := 0.35
const CRACK_TIME := 0.62
const BREAK := 1.15
## Of the cracking: when each jolt comes, and how far the cracks are after it (0..1).
const JOLTS: Array[Vector2] = [Vector2(0.0, 0.34), Vector2(0.26, 0.64), Vector2(0.46, 1.0)]
const JOLT_TIME := 0.1
## Of the growth: when the great crystal shoots up, the last of the small ones; how long one
## takes.
const SEALED := 0.42
const LAST := 0.68
const SHOOT := 0.24
## The great crystal's half-width, length and point; how high it holds them, art pixels.
const GREAT := Vector3(22.0, 56.0, 28.0)
const HELD := 11.0
## The small ones round it, and how far their feet are from the Wanderer's.
const AROUND := 11
const RING := Vector2(33.0, 13.0)
## The crystals' view, art pixels, and the Wanderer's feet in it.
const VIEW := Vector2i(176, 150)
const FOOT := Vector2(88.0, 116.0)
## How far the rime and the cracks go, of the way to the screen's farthest corner (_reach).
const FROST := 1.5
const RUN := 1.35
## The break runs to that corner in this long; the floor is gone this long after it.
const BREAK_RUN := 0.38
const FLOOR_GONE := 1.12
## The tumbling once free, turns a second. It goes by whole steps of a turn.
const SPIN := Vector2(0.7, 0.12)
const SPIN_STEPS := 16
## Art pixels the plates' map reaches past the screen, for the shake.
const MARGIN := 10
## The floor lies aslant (crystal_floor.gdshader).
const PLAN := Vector2(1.0, 1.5)
const BREAK_SHAKE := 7.0
const FLASH_TIME := 0.16

const ICE := Color8(222, 242, 250)
const PALE := Color8(140, 190, 222)
const DUSK := Color8(56, 94, 144)
const VOID_SPARK := Color(0.72, 0.56, 1.0)
## The Wanderer in the ice: bluer, dark against the light round them.
const FROZEN := Color(0.5, 0.68, 0.98)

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
## Real seconds of throw_out(), and since the crystal broke (negative before it).
var _at := 0.0
var _air := -GROW - HUSH - CRACK_TIME
var _jolted := 0
var _broken := false
## The floor is gone, the map hidden.
var _is_inside := false
## The canvas as the camera saw it at first, and the screen: the picture lies on that.
var _canvas := Transform2D.IDENTITY
var _screen := Vector2.ZERO
## Screen units per art pixel.
var _art := 4.0
## Art pixels over the floor's plan from the Wanderer to the screen's farthest corner.
var _reach := 230.0
## The crystals, far to near: foot, lean, half-width; length, point; when each shoots up.
var _spots: Array[Vector4] = []
var _sizes: Array[Vector2] = []
var _starts: Array[float] = []
var _great := 0
## Which have come out already.
var _out := {}
var _floor: ColorRect
var _floor_material: ShaderMaterial
## The crystals behind the Wanderer and before them.
var _crystals: Array[ShaderMaterial] = []
var _crystal_views: Array[SubViewport] = []
var _crystal_sprites: Array[Sprite2D] = []
var _shards: NelvarCrystalShards
## What lies on the map as it was at first: the crystals, the Wanderer, the spray.
var _under: Node2D
var _flash: ColorRect
var _spray: NelvarSparks
var _flyer: NelvarThrownBody
var _turned := 0.0


func _ready() -> void:
	name = "Crystal"
	# After the camera has moved this frame, before the map's backdrops follow it (100).
	process_priority = 50
	_data = rejection.map.get(&"data")
	var visit: NelvarVisit = rejection.map.get(&"visit")
	_rng = visit.rng("crystal") if visit != null else RandomNumberGenerator.new()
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
		_freeze(real)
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


# --- The crystal ---------------------------------------------------------------------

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
	_plan_crystals()
	_make_picture(player)
	play(GROWING, 0.0)
	var whole := GROW + HUSH + CRACK_TIME + BREAK
	var tween := real_tween(self)
	tween.tween_property(self, "_at", whole, whole)
	await tween.finished


## Where the crystals grow: small ones round the great one, leaning out, the ones before the
## Wanderer low.
func _plan_crystals() -> void:
	var made: Array[Array] = [[Vector4(0.0, 5.0, 0.0, GREAT.x), Vector2(GREAT.y, GREAT.z), SEALED]]
	for i in AROUND:
		var way := Vector2.from_angle(TAU * (i + _rng.randf_range(-0.3, 0.3)) / AROUND)
		var foot := Vector2(0.0, 5.0) + way * RING * _rng.randf_range(0.75, 1.1)
		var near := maxf(way.y, 0.0)
		var tall := _rng.randf_range(16.0, 40.0) * (1.0 - 0.62 * near)
		var wide := _rng.randf_range(4.5, 9.0)
		made.append([Vector4(foot.x, foot.y, way.x * _rng.randf_range(0.35, 0.75), wide),
			Vector2(tall, wide * _rng.randf_range(1.3, 1.9)), _rng.randf_range(0.0, LAST)])
	made.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for crystal in made:
		if crystal[0].w == GREAT.x:
			_great = _spots.size()
		_spots.append(crystal[0])
		_sizes.append(crystal[1])
		_starts.append(crystal[2])


## The screen layer: the floor, the crystals and the Wanderer's copy between them, the shards,
## the spray, the flash.
func _make_picture(player: NelvarPlayer) -> void:
	var layer := CanvasLayer.new()
	layer.name = "Freeze"
	layer.layer = NelvarRuptureSigns.VIGNETTE_LAYER
	add_child(layer)
	var salt := _rng.randf_range(0.0, 500.0)

	_floor = _screen_rect("Floor")
	_floor_material = ShaderMaterial.new()
	_floor_material.shader = FLOOR_SHADER
	_floor.material = _floor_material
	_floor_material.set_shader_parameter(&"screen", _screen)
	_floor_material.set_shader_parameter(&"art", _art)
	_floor_material.set_shader_parameter(&"salt", salt)
	layer.add_child(_floor)

	_under = Node2D.new()
	layer.add_child(_under)
	var foot := (player.global_position / STEP).floor()
	var corner := (_canvas.affine_inverse() * Vector2.ZERO / STEP).floor()
	var pixels := Vector2i((_screen / _art).ceil()) + Vector2i.ONE
	var from := foot - corner
	_reach = (from.max(Vector2(pixels) - from) * PLAN).length()
	_floor_material.set_shader_parameter(&"spread", _reach / BREAK_RUN)
	var plates := art_view("Plates", pixels + Vector2i.ONE * MARGIN * 2, true)
	var plate_map := backdrop(plates, PLATES_SHADER)
	var center := foot - corner + Vector2.ONE * MARGIN
	plate_map.set_shader_parameter(&"size", Vector2(plates.size))
	plate_map.set_shader_parameter(&"center", center)
	plate_map.set_shader_parameter(&"salt", salt)
	plates.render_target_update_mode = SubViewport.UPDATE_ONCE
	_floor_material.set_shader_parameter(&"plates", plates.get_texture())
	_floor_material.set_shader_parameter(&"center", center)
	for near: bool in [false, true]:
		var view := art_view("Near" if near else "Far", VIEW, false)
		var made := backdrop(view, CRYSTAL_SHADER)
		made.set_shader_parameter(&"size", Vector2(VIEW))
		made.set_shader_parameter(&"center", FOOT)
		made.set_shader_parameter(&"front", near)
		made.set_shader_parameter(&"count", _spots.size())
		made.set_shader_parameter(&"spots", _spots)
		made.set_shader_parameter(&"great", _great)
		made.set_shader_parameter(&"salt", salt)
		var sprite := shown(view, _art)
		sprite.position = _canvas * ((foot - FOOT) * STEP)
		_crystals.append(made)
		_crystal_views.append(view)
		_crystal_sprites.append(sprite)
	_under.add_child(_crystal_sprites[0])
	var with_them := Node2D.new()
	with_them.transform = _canvas
	_under.add_child(with_them)
	_flyer = NelvarThrownBody.of(player)
	with_them.add_child(_flyer)
	_under.add_child(_crystal_sprites[1])

	var flying := art_view("Shards", pixels, true)
	_shards = NelvarCrystalShards.new()
	_shards.position = foot - corner
	flying.add_child(_shards)
	var shards := shown(flying, _art)
	shards.position = _canvas * (corner * STEP)
	_under.add_child(shards)

	var on_map := Node2D.new()
	on_map.transform = _canvas
	_under.add_child(on_map)
	_spray = NelvarSparks.new()
	_spray.name = "Spray"
	_spray.real_time = true
	on_map.add_child(_spray)

	_flash = _screen_rect("Flash")
	_flash.color = Color(ICE, 0.0)
	layer.add_child(_flash)
	_freeze(0.0)


func _screen_rect(title: String) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = title
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	return rect


## The throw, every frame from its start on; under the Void's cracks they go on hanging there.
func _freeze(real: float) -> void:
	var cracking := _at - GROW - HUSH
	_air = cracking - CRACK_TIME
	var shake := 0.0
	if _at < GROW:
		_grow()
		shake = 0.8 + 1.4 * smoothstep(SEALED, SEALED + 0.08, _at) * (1.0 - smoothstep(SEALED + 0.08, GROW, _at))
	elif cracking >= 0.0 and _air < 0.0:
		shake = _crack(cracking)
	elif _air >= 0.0:
		if not _broken:
			_break()
		shake = BREAK_SHAKE * maxf(1.0 - _air / 0.6, 0.0)
		_shards.advance(real)
		_drift(real)
	_floor_material.set_shader_parameter(&"time", _time)
	_floor_material.set_shader_parameter(&"frost", _reach * FROST * ease(minf(_at / GROW, 1.0), 1.7))
	_floor_material.set_shader_parameter(&"dusk", smoothstep(0.2, GROW + HUSH, _at))
	_floor_material.set_shader_parameter(&"broken", _air)
	if not _broken:
		_show_crystals(cracking)
	_flash.color.a = 0.6 * Settings.flash_scale() * clampf(1.0 - _air / FLASH_TIME, 0.0, 1.0) if _broken else 0.0
	_place(shake)
	if not _is_inside and _air >= FLOOR_GONE:
		_go_inside()


## How much of crystal `i` is out: it shoots up and settles with a ring.
func _out_of(i: int) -> float:
	var t := clampf((_at - _starts[i]) / SHOOT, 0.0, 1.0)
	return 1.0 - pow(1.0 - t, 3.0) * cos(t * 6.0)


func _show_crystals(cracking: float) -> void:
	var bodies: Array[Vector3] = []
	for i in _spots.size():
		bodies.append(Vector3(_sizes[i].x, _sizes[i].y, _out_of(i)))
	var glint := clampf((_at - GROW + 0.08) / (HUSH + 0.05), 0.0, 1.0)
	for made in _crystals:
		made.set_shader_parameter(&"bodies", bodies)
		made.set_shader_parameter(&"glint", glint)
		made.set_shader_parameter(&"cracks", _cracks_at(cracking))
		made.set_shader_parameter(&"time", _time)
	_floor_material.set_shader_parameter(&"run", _reach * RUN * maxf(_cracks_at(cracking) - 0.3, 0.0) / 0.7)


## How far the cracks have run `cracking` seconds after the first jolt, 0..1.
func _cracks_at(cracking: float) -> float:
	var far := 0.0
	for jolt in JOLTS:
		if cracking >= jolt.x:
			far = lerpf(far, jolt.y, ease(minf((cracking - jolt.x) / JOLT_TIME, 1.0), 0.4))
	return far


## The crystals shoot up; the great one takes the Wanderer up with it, and they are still.
func _grow() -> void:
	for i in _starts.size():
		if _at >= _starts[i] and not _out.has(i):
			_out[i] = true
			_chip(_spots[i], i == _great)
	var sealed := clampf(_out_of(_great), 0.0, 1.0)
	if sealed > 0.0:
		_flyer.stop()
	_flyer.position = _flyer.stood - Vector2(0.0, roundf(HELD * sealed)) * STEP
	_flyer.modulate = Color.WHITE.lerp(FROZEN, sealed)


## Chips of ice off the floor where a crystal comes out.
func _chip(spot: Vector4, is_great: bool) -> void:
	var at := _flyer.feet + Vector2(spot.x, spot.y) * STEP
	for i in 46 if is_great else 9:
		var way := Vector2.from_angle(randf() * TAU)
		var color: Color = [ICE, PALE, DUSK].pick_random()
		_spray.emit(at + way * Vector2(1.0, 0.45) * spot.w * STEP, Vector2(way.x * randf_range(40.0, 260.0), -randf_range(90.0, 420.0)),
			color, randf_range(0.25, 0.6), color, Vector2.ONE * randi_range(1, 2), 1300.0)
	if not is_great:
		play(CRACK, -13.0)


## The cracks jolt on; how hard it shakes.
func _crack(cracking: float) -> float:
	var shake := 0.0
	for i in JOLTS.size():
		var since := cracking - JOLTS[i].x
		if since < 0.0:
			break
		shake = (1.6 + 1.4 * i) * maxf(1.0 - since / 0.16, 0.0)
		if i >= _jolted:
			_jolted = i + 1
			if i == 0:
				play(BREAKING, 0.0)
			for k in 12 + 10 * i:
				var way := Vector2.from_angle(randf() * TAU)
				_spray.emit(_flyer.position + way * Vector2(20.0, 34.0) * STEP * JOLTS[i].y, way * randf_range(60.0, 260.0),
					VOID_SPARK if randf() < 0.6 else ICE, randf_range(0.25, 0.55), Color(VOID_SPARK, 0.0),
					Vector2.ONE * randi_range(1, 2), 300.0)
	return shake


## The crystals fly to pieces, the floor begins to go.
func _break() -> void:
	_broken = true
	_flyer.drop_shadow()
	_flyer.stop(false)
	_floor_material.set_shader_parameter(&"run", _reach * RUN)
	for i in _crystal_views.size():
		_crystal_sprites[i].visible = false
		_crystal_views[i].render_target_update_mode = SubViewport.UPDATE_DISABLED
	(get_node(^"Shards") as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var heart := Vector2(0.0, -24.0)
	for i in _spots.size():
		_shards.burst(Vector2(_spots[i].x, _spots[i].y), _spots[i].z, _sizes[i].x + _sizes[i].y * 0.6, _spots[i].w, heart,
			64 if i == _great else 7)
	for i in 130:
		var way := Vector2.from_angle(randf() * TAU)
		var color: Color = VOID_SPARK if randf() < 0.35 else [ICE, PALE].pick_random()
		_spray.emit(_flyer.position + way * randf_range(4.0, 26.0) * STEP, way * randf_range(120.0, 900.0), color,
			randf_range(0.4, 1.0), Color(color, 0.0), Vector2.ONE * randi_range(1, 3), 160.0, 2.0)


## The Wanderer free, over nothing: turning ever slower, the light going violet.
func _drift(real: float) -> void:
	var calm := smoothstep(0.0, BREAK, _air)
	_turned += real * TAU * lerpf(SPIN.x, SPIN.y, calm)
	var sway := Vector2(sin(_time * 2.1) * 10.0, cos(_time * 1.6) * 7.0) * calm
	var up := HELD + 9.0 * sin(minf(_air / 0.5, 1.0) * PI * 0.5) - 8.0 * calm
	_flyer.position = _flyer.stood + (sway / STEP - Vector2(0.0, up)).round() * STEP
	_flyer.rotation = roundf(_turned / TAU * SPIN_STEPS) * TAU / SPIN_STEPS
	_flyer.modulate = FROZEN.lerp(Color(1.0, 0.9, 1.15), calm)


## The picture on the map, the camera jumping by up to `shake` art pixels and it with the map.
func _place(shake: float) -> void:
	shake *= Settings.camera_shake_scale()
	var jump := Vector2(roundf(randf_range(-shake, shake)), roundf(randf_range(-shake, shake))) * STEP
	rejection.player.camera.offset = Vector2.ZERO if _is_inside else jump
	var canvas := get_viewport().get_canvas_transform()
	_under.transform = canvas * _canvas.affine_inverse()
	_floor_material.set_shader_parameter(&"feet", canvas * ((_flyer.feet / STEP).floor() * STEP))


## No plate of the floor is left: the map need not be drawn.
func _go_inside() -> void:
	_is_inside = true
	rejection.player.camera.offset = Vector2.ZERO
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
