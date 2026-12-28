class_name NelvarCraterExpulsion
extends NelvarExpulsion
## The volcano throws the Wanderer out (NelvarExpulsion, GDD §1.2): all of it erupts, the
## whole lake is its vent.
##
## While the reality tears the lake brightens, boils and swells along its shores
## (NelvarCraterMain.unrest), the floes rock on it (NelvarCraterData.Quake), the ground shakes, the rim cracks and the lava shines
## through (NelvarEruptionCrack). Only signs: nothing hurts, no shore moves.
##
## throw_out(), by its own clock (_fly()):
## - the flood (FLOOD): a crack runs round the rock under the Wanderer, the lava comes over the
##   brim and rolls over the whole map (eruption_lava.gdshader), and the rock breaks loose and
##   floats up, a slab with them on it (eruption_slab.gdshader). On a stone in the lake the
##   whole stone is the slab, on a broad floe the piece of it under them;
## - the blast: the whole surface swells and goes up at once, a wall of lava wider than the
##   screen. It carries the slab, the slab flies to pieces, the Wanderer tumbles on up; black
##   smoke (eruption_smoke.gdshader) closes over them till the Void's cracks open.
##
## From the flood on the picture is on a screen layer over the map's, lying on the map as the
## camera sees it: the lava and the slab in a view of one fragment per art pixel, the smoke in
## another, the Wanderer a copy of their body. The camera's drawing back is that layer's too.
## The map itself, all under lava, is not drawn from then on. So little is changed outside:
## the Wanderer hidden, the map hidden, the camera's shake during the flood.

const LAVA_SHADER := preload("res://locations/fire/crater/eruption_lava.gdshader")
const SLAB_SHADER := preload("res://locations/fire/crater/eruption_slab.gdshader")
const SMOKE_SHADER := preload("res://locations/fire/crater/eruption_smoke.gdshader")
const RUMBLE := preload("res://assets/audio/sfx/rejection_eruption_rumble.wav")
const SURGE := preload("res://assets/audio/sfx/rejection_eruption_flood.wav")
const BLAST := preload("res://assets/audio/sfx/rejection_eruption_blast.wav")
const CRACK := preload("res://assets/audio/sfx/giant_crack.tres")
## Not GameSettings: the tests compile this before the autoloads exist.
const Settings := preload("res://core/game_settings.gd")
const STEP := NelvarFireData.PIXEL

## Cracks over the rupture; the n-th opens at progress (n / CRACKS) ^ PACE.
const CRACKS := 10
const PACE := 0.7
## Half-size of the first and of the last ones, art pixels.
const FIRST_LENGTH := 13.0
const LAST_LENGTH := 30.0
const OPEN_TIME := 0.9
## How far from the Wanderer they open, world units; of TRIES places the nearest to the lava.
const RING := Vector2(90.0, 330.0)
const TRIES := 10
## Seconds between the lake's splashes at the rupture's start and end.
const SPLASH_EVERY := Vector2(0.7, 0.1)
## Seconds the lake takes to rise to where the rupture is (/rejection starts at its end).
const UNREST_TIME := 0.5

## throw_out() in real seconds: the lava floods the map, then the blast and the flight.
const FLOOD := 1.0
const FLIGHT := 1.3
## Of the flood: the crack is round the slab by then, the slab breaks loose, the lava has
## covered everything, the surface swells till the end.
const CRACK_ROUND := 0.32
const LOOSE := 0.36
const FLOODED := 0.78
## Of the flight: the slab flies to pieces; the smoke covers the screen between these. From
## the end of it on nothing of the lava is seen.
const SHATTER := 0.17
const SMOKE_FROM := 0.2
const COVERED := 0.8
## The slab's half-size, art pixels, and how high its side stands out of the lava.
const SLAB := Vector2(32.0, 24.0)
const SLAB_SIDE := 5.0
## WAYS and PIECES in its shader; the pieces' speeds, art pixels a second, and their fall.
const WAYS := 48
const PIECES := 9
const PIECE_SPEED := Vector2(70.0, 190.0)
const PIECE_LIFT := 210.0
const PIECE_FALL := 620.0
## At most this many floes flood by their own outlines (its shader's).
const MAX_FLOES := 64
## The camera draws back by this at the blast, in this time.
const DRAWN_BACK := 0.82
const DRAW_BACK_TIME := 0.2
## Art pixels the picture reaches past the screen, for the shake.
const MARGIN := 10
## How far ahead of the wall the Wanderer is thrown, world units.
const LEAP := 170.0
## The smoke rushing down past the Wanderer, art pixels a second: at first, and later.
const RUSH := Vector2(330.0, 95.0)
## The tumbling, turns a second: at first, and later. It goes by whole steps of a turn.
const SPIN := Vector2(1.9, 0.22)
const SPIN_STEPS := 16
const BLAST_SHAKE := 7.0
const FLASH_TIME := 0.16

const SPARK := Color8(255, 236, 160)
const EMBER := Color8(246, 130, 52)
const COAL := Color8(120, 36, 24)
const ROCKS: Array[Color] = [Color8(40, 28, 32), Color8(70, 50, 50), Color8(110, 82, 74)]
const VOID_SPARK := Color(0.72, 0.56, 1.0)

var cracks: Array[NelvarEruptionCrack] = []

var _data: NelvarCraterData
var _embers: NelvarEmbers
var _geysers: NelvarGeysers
var _rng: RandomNumberGenerator
var _signs: NelvarRuptureSigns
var _sparks: NelvarSparks
var _opened := 0
var _splash := 0.0
var _time := 0.0
var _unrest := 0.0

var _thrown := false
## Real seconds of throw_out(), and since the blast (negative during the flood).
var _at := 0.0
var _air := -FLOOD
var _is_loose := false
var _is_flooded := false
var _burst := false
var _shattered := false
## How high the slab was as it flew to pieces, art pixels.
var _slab_lift := 0.0
## The canvas as the camera saw it at first, and the screen: the picture lies on that.
var _canvas := Transform2D.IDENTITY
var _screen := Vector2.ZERO
var _layer: CanvasLayer
## What moves with the map: the lava and the slab, and over the smoke the Wanderer.
var _under: Node2D
var _over: Node2D
var _lava_view: SubViewport
var _lava: ShaderMaterial
var _slab_rect: ColorRect
var _slab: ShaderMaterial
## How far the slab reaches from its middle, art pixels; how far in the lava has to come to
## cover all that is seen.
var _slab_reach := 0.0
var _flood_reach := 0.0
var _slab_seeds: Array[Vector2] = []
var _slab_speeds: Array[Vector3] = []
var _smoke_view: SubViewport
var _smoke: Sprite2D
var _smoke_material: ShaderMaterial
var _flash: ColorRect
var _spray: NelvarSparks
var _flyer: Node2D
## Where the flyer's middle was as they stood, and their feet.
var _stood := Vector2.ZERO
var _feet := Vector2.ZERO
var _turned := 0.0
var _scroll := 0.0
## What of the map is not drawn: [node, property, what it was].
var _hidden: Array[Array] = []


func _ready() -> void:
	name = "Eruption"
	# After the camera has moved this frame, before the map's backdrops follow it (100).
	process_priority = 50
	_data = rejection.map.get(&"data")
	_embers = rejection.map.get(&"embers")
	_geysers = rejection.map.get(&"geysers")
	if _data != null:
		_data.shake_floes(true)
	var visit: NelvarVisit = rejection.map.get(&"visit")
	_rng = visit.rng("eruption") if visit != null else RandomNumberGenerator.new()
	_signs = NelvarRuptureSigns.new()
	_signs.setup(rejection, RUMBLE)
	add_child(_signs)
	_sparks = NelvarSparks.new()
	_sparks.name = "Sparks"
	_sparks.z_index = 27
	add_child(_sparks)


## Freed at any moment (healed, the change failed): the lake lies still again, the map and the
## Wanderer are seen, the camera is back.
func _exit_tree() -> void:
	rejection.map.set(&"unrest", 0.0)
	if _data != null:
		_data.shake_floes(false)
	for entry in _hidden:
		if is_instance_valid(entry[0]):
			(entry[0] as Node).set(entry[1], entry[2])
	_hidden.clear()
	var player := rejection.player
	if not _thrown or not is_instance_valid(player):
		return
	player.visible = true
	if player.is_inside_tree():
		player.camera.offset = Vector2.ZERO


## Not over the lava, nor where a floe is about to sink from under them (they fall in), nor on
## a floe whose art is not in yet.
func can_throw() -> bool:
	if not super() or _data == null:
		return false
	var at := rejection.player.global_position
	if _data.lava_depth_at(at, _data.now + 0.8) > 0.0:
		return false
	var floe := _data.carrier_at(at, _data.now, 0.0)
	return floe == null or _floe_node(floe) != null


func _process(delta: float) -> void:
	var player := rejection.player
	if _data == null or not is_instance_valid(player):
		return
	var real := delta / maxf(Engine.time_scale, 0.001) if _thrown else delta
	_time += real
	var progress := rejection.rupture_progress()
	_unrest = move_toward(_unrest, progress, real / UNREST_TIME)
	rejection.map.set(&"unrest", _unrest)
	if _thrown:
		_fly(real)
		if _is_flooded:
			return
	else:
		while _opened < CRACKS and progress >= pow(float(_opened) / CRACKS, PACE):
			_open(player.global_position, float(_opened) / (CRACKS - 1))
			_opened += 1
	for crack in cracks:
		crack.time = _time
		crack.ride()
		crack.reach = minf(crack.reach + real / OPEN_TIME, 1.0)
		crack.heat = lerpf(crack.heat, 0.35 + 0.35 * progress + 0.25 * _signs.pulse * progress, minf(real * 4.0, 1.0))
		if randf() < real * (2.0 + progress * 7.0):
			_spit(crack.mouth())
	_boil(real, progress)


# --- While the reality tears ---------------------------------------------------------

## Sparks out of a crack's mouth, now and then a tongue of flame or a mote of the Void.
func _spit(at: Vector2) -> void:
	if at == Vector2.INF:
		return
	_sparks.emit(at, Vector2(randf_range(-26.0, 26.0), -randf_range(50.0, 150.0)), SPARK, randf_range(0.4, 0.9),
		Color(COAL, 0.0), Vector2.ONE, 60.0)
	if randf() < 0.45:
		_embers.flame(at, 1, 2.0)
	if randf() < 0.3:
		_sparks.emit(at, Vector2(randf_range(-6.0, 6.0), -randf_range(25.0, 70.0)), VOID_SPARK,
			randf_range(0.8, 1.5), Color(VOID_SPARK, 0.0), Vector2(1.0, 2.0))


## The lake boils all over: low splashes, more and more of them, none of them high.
func _boil(real: float, progress: float) -> void:
	_splash -= real
	if _splash > 0.0:
		return
	_splash = lerpf(SPLASH_EVERY.x, SPLASH_EVERY.y, progress) * randf_range(0.6, 1.4)
	var view := NelvarViewRect.of(get_viewport())
	for i in 3:
		var at := view.position + Vector2(randf(), randf()) * view.size
		if _data.lava_depth_at(at, _data.now) > 12.0:
			_geysers.fountain(at, randi_range(2, 4), 0.35 + 0.15 * progress)
			_embers.flame(at, 2, 8.0)
			return


## The next crack somewhere round the Wanderer, by the lava rather than far from it, `late`
## 0..1 (later ones are bigger). None if there is too little rock about: the lake boils all
## the same.
func _open(round_point: Vector2, late: float) -> void:
	var size := lerpf(FIRST_LENGTH, LAST_LENGTH, late)
	var best := Vector2.INF
	var nearest := INF
	for i in TRIES:
		var way := Vector2.from_angle(_rng.randf() * TAU) * Vector2(1.0, 0.7)
		var at := ((round_point + way * _rng.randf_range(RING.x, RING.y)) / STEP).floor() * STEP
		if not NelvarEruptionCrack.is_rock(_data, at) or _crowded(at, size):
			continue
		# A floe that sinks would go down from under it.
		var floe := _data.carrier_at(at, _data.now, 0.0)
		if floe != null and floe.sinks():
			continue
		var inland := -_data.lava_depth_at(at, _data.now)
		if inland < nearest:
			nearest = inland
			best = at
	if best == Vector2.INF:
		return
	_add_crack(best, size, _rng.randi_range(3, 5))
	_signs.kick()
	_embers.burst(best, 8, 0.8)
	_sparks.burst(best, 14, Vector2(60.0, 190.0), EMBER, Vector2(0.3, 0.7), Color(COAL, 0.0), 260.0,
		Vector2.UP, 1.1)
	_sparks.burst(best, 5, Vector2(20.0, 60.0), VOID_SPARK, Vector2(0.6, 1.1), Color(VOID_SPARK, 0.0), -30.0)
	_play(CRACK, -7.0)


func _crowded(at: Vector2, size: float) -> bool:
	return cracks.any(func(crack: NelvarEruptionCrack) -> bool:
		return crack.position.distance_to(at) < (crack.length + size) * STEP * 0.7)


func _add_crack(at: Vector2, size: float, arms: int) -> void:
	var crack := NelvarEruptionCrack.new()
	crack.setup(_data, at, size, arms, _rng)
	crack.z_index = -1
	crack.reach = 0.0
	add_child(crack)
	cracks.append(crack)


# --- The eruption --------------------------------------------------------------------

func throw_out() -> void:
	var player := rejection.player
	_thrown = true
	# No two flights go through the same smoke.
	_scroll = randf_range(0.0, 3000.0)
	_sparks.real_time = true
	player.camera.offset = Vector2.ZERO
	_canvas = get_viewport().get_canvas_transform()
	_screen = get_viewport().get_visible_rect().size
	_make_picture(player)
	_play(CRACK, -3.0)
	_play(SURGE, -1.0)
	var tween := real_tween(self)
	tween.tween_property(self, "_at", FLOOD + FLIGHT, FLOOD + FLIGHT)
	await tween.finished


## The screen layer: the lava and the slab, the smoke, the spray, the Wanderer's copy, the flash.
func _make_picture(player: NelvarPlayer) -> void:
	var art := STEP * _canvas.get_scale().x
	_layer = CanvasLayer.new()
	_layer.name = "Flight"
	_layer.layer = NelvarRuptureSigns.VIGNETTE_LAYER
	add_child(_layer)

	# All that is seen once the camera has drawn back, and a little more.
	var middle := _screen * 0.5
	var corner := _canvas.affine_inverse() * (middle - middle / DRAWN_BACK)
	var base := Vector2i((corner / STEP).floor()) - Vector2i.ONE * MARGIN
	var pixels := Vector2i((_screen / DRAWN_BACK / art).ceil()) + Vector2i.ONE * (MARGIN * 2 + 1)
	_under = Node2D.new()
	_layer.add_child(_under)
	_lava_view = _art_view("Lava", pixels, false)
	_lava = _backdrop(_lava_view, LAVA_SHADER)
	_lava.set_shader_parameter(&"base_pixel", Vector2(base))
	_lava.set_shader_parameter(&"size", Vector2(pixels))
	var foot := Vector2i((player.global_position / STEP).floor())
	_flood_from_shores(Rect2(Vector2(base) * STEP, Vector2(pixels) * STEP))
	_cut_slab(foot, base, pixels)
	var lava := _shown(_lava_view, art)
	lava.position = _canvas * (Vector2(base) * STEP)
	_under.add_child(lava)

	pixels = Vector2i((_screen / art).ceil()) + Vector2i.ONE
	_smoke_view = _art_view("Smoke", pixels, true)
	_smoke_material = _backdrop(_smoke_view, SMOKE_SHADER)
	_smoke_material.set_shader_parameter(&"size", Vector2(pixels))
	_smoke_material.set_shader_parameter(&"source", (_canvas * player.global_position).x / art)
	_smoke = _shown(_smoke_view, art)
	_smoke.visible = false
	_layer.add_child(_smoke)

	_over = Node2D.new()
	_layer.add_child(_over)
	var over_map := Node2D.new()
	over_map.transform = _canvas
	_over.add_child(over_map)
	_spray = NelvarSparks.new()
	_spray.name = "Spray"
	_spray.real_time = true
	over_map.add_child(_spray)
	_make_flyer(player, over_map)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(SPARK, 0.0)
	_layer.add_child(_flash)


## The Wanderer's copy, on the map as they stand; they themselves are hidden.
func _make_flyer(player: NelvarPlayer, over_map: Node2D) -> void:
	var body := player.body_visual
	var sprites := body.sprites()
	var top := sprites[sprites.size() - 1]
	_feet = player.global_position
	_stood = body.global_position + (top.position + top.offset) * body.global_scale
	_flyer = Node2D.new()
	_flyer.name = "Flyer"
	_flyer.position = _stood
	over_map.add_child(_flyer)
	var copy := Node2D.new()
	copy.name = "Copy"
	copy.position = body.global_position - _stood
	copy.scale = body.global_scale
	copy.modulate = body.modulate
	_flyer.add_child(copy)
	for sprite in sprites:
		# No signals: they would reach the body itself.
		var twin := sprite.duplicate(0) as AnimatedSprite2D
		if sprite.material is ShaderMaterial:
			twin.material = sprite.material.duplicate()
		copy.add_child(twin)
		twin.play(sprite.animation)
		twin.set_frame_and_progress(sprite.frame, sprite.frame_progress)
		twin.speed_scale = 1.0 / maxf(Engine.time_scale, 0.1)
	player.visible = false


## A view of `pixels` art pixels, a fragment each.
func _art_view(title: String, pixels: Vector2i, still: bool) -> SubViewport:
	var view := SubViewport.new()
	view.name = title
	view.disable_3d = true
	view.transparent_bg = true
	view.size = pixels
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED if still else SubViewport.UPDATE_ALWAYS
	add_child(view)
	return view


## `shader` over all of `view`; its material.
func _backdrop(view: SubViewport, shader: Shader) -> ShaderMaterial:
	var rect := ColorRect.new()
	rect.size = Vector2(view.size)
	rect.material = ShaderMaterial.new()
	(rect.material as ShaderMaterial).shader = shader
	view.add_child(rect)
	return rect.material


## `view` on the screen, `art` units an art pixel.
func _shown(view: SubViewport, art: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.centered = false
	sprite.texture = view.get_texture()
	sprite.scale = Vector2.ONE * art
	return sprite


## The lava is told the shores it comes from: the lake's (the floor's own numbers) and those of
## the floes seen in `seen` (world); how far in it has to come to cover all of it.
func _flood_from_shores(seen: Rect2) -> void:
	var floor_material: ShaderMaterial = rejection.map.get(&"ground").backdrop_material()
	for parameter: StringName in [&"noise_offset", &"lake_center", &"lake_axes", &"lake_amp", &"lake_phase",
			&"cape_line", &"cape_form", &"cape_count", &"cape_blend"]:
		_lava.set_shader_parameter(parameter, floor_material.get_shader_parameter(parameter))
	var reach := 0.0
	# The way to the lake is longest in a corner.
	for corner: Vector2 in [seen.position, seen.end, Vector2(seen.position.x, seen.end.y), Vector2(seen.end.x, seen.position.y)]:
		reach = maxf(reach, -_data.lava_depth(corner))
	var places: Array[Vector4] = []
	var rows := PackedFloat32Array()
	for floe in _data.floes:
		var at := floe.position_at(_data.now)
		if places.size() >= MAX_FLOES or not seen.grow(floe.outer).has_point(at) or floe.sink_at(_data.now) > 0.5:
			continue
		places.append(Vector4(at.x, at.y, floe.radii.size(), floe.outer))
		var row := floe.radii.duplicate()
		row.resize(NelvarCraterData.ISLE_SAMPLES)
		rows.append_array(row)
		reach = maxf(reach, floe.inner)
	_flood_reach = reach / STEP + 24.0
	_lava.set_shader_parameter(&"floe_count", places.size())
	if not places.is_empty():
		_lava.set_shader_parameter(&"floe_tex", ImageTexture.create_from_image(Image.create_from_data(
			NelvarCraterData.ISLE_SAMPLES, places.size(), false, Image.FORMAT_RF, rows.to_byte_array())))
	places.resize(MAX_FLOES)
	_lava.set_shader_parameter(&"floes", places)


## The slab: the ground round `foot` (world art pixel) as far as it goes, its outline, its
## picture, its pieces.
func _cut_slab(foot: Vector2i, base: Vector2i, pixels: Vector2i) -> void:
	var floe := _data.carrier_at((Vector2(foot) + Vector2.ONE * 0.5) * STEP, _data.now, 0.0)
	var radii := PackedFloat32Array()
	var bend := Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU
	_slab_reach = 0.0
	for i in WAYS:
		var angle := TAU * i / WAYS
		var way := Vector2.from_angle(angle)
		var radius := (way / SLAB).length()
		radius = (1.0 + 0.1 * sin(angle * 3.0 + bend.x) + 0.07 * sin(angle * 5.0 + bend.y) + 0.05 * sin(angle * 11.0 + bend.z)) / radius
		if floe != null and not floe.broad:
			# A stone in the lake is the slab, all of it.
			radius = floe.outer * 2.0 / STEP
		radii.append(_ground_along(Vector2(foot) * STEP, way, radius))
		_slab_reach = maxf(_slab_reach, radii[i])
	var half := ceili(_slab_reach) + 2
	var view := _art_view("Ground", Vector2i.ONE * half * 2, true)
	if floe != null:
		var node := _floe_node(floe)
		var copy: Sprite2D = node.portrait()
		copy.position = (node.position / STEP).round() - Vector2(foot - Vector2i.ONE * half)
		view.add_child(copy)
	else:
		var rect := ColorRect.new()
		rect.size = Vector2.ONE * half * 2.0
		var floor_material: ShaderMaterial = rejection.map.get(&"ground").backdrop_material().duplicate()
		floor_material.set_shader_parameter(&"base_pixel", Vector2(foot - Vector2i.ONE * half))
		floor_material.set_shader_parameter(&"sea_size", rect.size)
		rect.material = floor_material
		view.add_child(rect)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE

	_lava.set_shader_parameter(&"slab_center", Vector2(foot))
	_lava.set_shader_parameter(&"slab_radii", radii)
	_slab_rect = ColorRect.new()
	_slab_rect.size = Vector2(pixels)
	_slab_rect.visible = false
	_slab = ShaderMaterial.new()
	_slab.shader = SLAB_SHADER
	_slab_rect.material = _slab
	_lava_view.add_child(_slab_rect)
	_slab.set_shader_parameter(&"size", Vector2(pixels))
	_slab.set_shader_parameter(&"center", Vector2(foot - base))
	_slab.set_shader_parameter(&"ground", view.get_texture())
	_slab.set_shader_parameter(&"radii", radii)
	_slab.set_shader_parameter(&"reach", _slab_reach * 1.6)
	# One piece in the middle, the others round it.
	for i in PIECES:
		var angle := TAU * (i + _rng.randf_range(-0.25, 0.25)) / (PIECES - 1)
		var out := Vector2.from_angle(angle)
		var middle := out * radii[posmod(roundi(angle / TAU * WAYS), WAYS)] * 0.62 if i < PIECES - 1 else Vector2.ZERO
		_slab_seeds.append(middle)
		var speed := out * _rng.randf_range(PIECE_SPEED.x, PIECE_SPEED.y) if i < PIECES - 1 else Vector2.ZERO
		_slab_speeds.append(Vector3(speed.x, speed.y * 0.6 - PIECE_LIFT * _rng.randf_range(0.5, 1.2), _rng.randf_range(-7.0, 7.0)))
	_slab.set_shader_parameter(&"seeds", _slab_seeds)
	_move_slab(0.0, 0.0)


## How far the ground goes from `from` (world) along `way`, art pixels, `most` at most.
func _ground_along(from: Vector2, way: Vector2, most: float) -> float:
	var edge := _data.lava_edge(from, way, most * STEP, STEP * 2.0)
	return maxf(minf(most, edge / STEP - 1.0), 5.0)


func _floe_node(floe: NelvarCraterData.Isle) -> NelvarCraterIsland:
	for node: NelvarCraterIsland in rejection.map.get(&"isle_nodes"):
		if node.isle == floe:
			return node
	return null


## The throw, every frame from its start on.
func _fly(real: float) -> void:
	_air = _at - FLOOD
	_lava.set_shader_parameter(&"time", _time)
	_slab.set_shader_parameter(&"time", _time)
	if _air < 0.0:
		_flood()
	else:
		_rise(real)


## The lava over the brim, the slab loose, the whole surface swelling at the end.
func _flood() -> void:
	_lava.set_shader_parameter(&"crack", ease(minf(_at / CRACK_ROUND, 1.0), 0.6))
	_lava.set_shader_parameter(&"gap", 1.2 + 14.0 * smoothstep(CRACK_ROUND * 0.6, FLOODED, _at))
	_lava.set_shader_parameter(&"flooded", _flood_reach * ease(minf(_at / FLOODED, 1.0), 1.5))
	var swell := smoothstep(FLOODED, FLOOD, _at)
	_lava.set_shader_parameter(&"swell", swell)
	if _at >= LOOSE and not _is_loose:
		_break_loose()
	if _at >= FLOODED and not _is_flooded:
		_is_flooded = true
		_hide_map()
	var lift := 0.0
	if _is_loose:
		# It bobs up out of the lava and rides on it.
		var since := _at - LOOSE
		lift = SLAB_SIDE * (1.0 - exp(-since * 9.0) * cos(since * 15.0)) + 5.0 * swell
	_move_slab(0.0, lift)
	_flyer.position = _stood - Vector2(0.0, roundf(lift)) * STEP
	_place(1.0 + 1.6 * _at / FLOOD + 2.0 * swell, 1.0)


func _break_loose() -> void:
	_is_loose = true
	_slab_rect.visible = true
	_play(CRACK, -1.0)
	for i in 70:
		var out := Vector2.from_angle(randf() * TAU)
		var at := _feet + out * SLAB * STEP * randf_range(0.75, 1.05)
		var color: Color = ROCKS.pick_random() if randf() < 0.6 else EMBER
		_spray.emit(at, out * randf_range(30.0, 170.0) + Vector2(0.0, -randf_range(60.0, 260.0)), color,
			randf_range(0.3, 0.6), color, Vector2.ONE * randi_range(1, 3), 900.0)


## From the blast on.
func _rise(real: float) -> void:
	if not _burst:
		_blow()
	_flash.color.a = 0.7 * Settings.flash_scale() * maxf(1.0 - _air / FLASH_TIME, 0.0)
	var covered := clampf((_air - SMOKE_FROM) / (COVERED - SMOKE_FROM), 0.0, 1.0)
	_smoke_material.set_shader_parameter(&"cover", ease(covered, 0.8))
	_smoke_material.set_shader_parameter(&"heat", lerpf(1.0, 0.25, smoothstep(0.5, FLIGHT, _air)))
	_smoke_material.set_shader_parameter(&"veins", smoothstep(COVERED - 0.1, FLIGHT, _air))
	_lava.set_shader_parameter(&"burst", _air)
	var drawn := lerpf(1.0, DRAWN_BACK, ease(minf(_air / DRAW_BACK_TIME, 1.0), 0.4))
	# Back again behind the smoke: only the Wanderer is seen of it.
	_place(BLAST_SHAKE * maxf(1.0 - _air / COVERED, 0.0), lerpf(drawn, 1.0, smoothstep(COVERED, FLIGHT, _air)))
	_float(real)
	if _air >= SHATTER and not _shattered:
		_shatter()
	if _air < COVERED:
		_move_slab(maxf(_air - SHATTER, 0.0), (_stood.y - _flyer.position.y) / STEP if not _shattered else _slab_lift)
	elif _under.visible:
		# Nothing of the lava is seen any more.
		_under.visible = false
		_lava_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


## The whole surface goes up.
func _blow() -> void:
	_burst = true
	_smoke.visible = true
	_smoke_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_play(BLAST, 0.0)
	# Gobs of lava and rock thrown up ahead of the wall, all along it.
	var seen := _canvas.affine_inverse() * Rect2(Vector2.ZERO, _screen)
	for i in 150:
		var at := Vector2(seen.position.x + randf() * seen.size.x, seen.end.y - randf() * seen.size.y * 0.5)
		var rock := randf() < 0.35
		var color: Color = ROCKS.pick_random() if rock else (SPARK if randf() < 0.5 else EMBER)
		_spray.emit(at, Vector2(randf_range(-90.0, 90.0), -randf_range(500.0, 1500.0)), color, randf_range(0.5, 1.0),
			color if rock else Color(COAL, 1.0), Vector2.ONE * randi_range(1, 4), 1300.0)
	for i in 30:
		var at := Vector2(seen.position.x + randf() * seen.size.x, seen.end.y - randf() * seen.size.y * 0.6)
		_spray.emit(at, Vector2(0.0, -randf_range(300.0, 900.0)), VOID_SPARK, randf_range(0.5, 1.0), Color(VOID_SPARK, 0.0),
			Vector2(1.0, 4.0))



## The slab flies to pieces under the Wanderer; from here on they have no shadow on it.
func _shatter() -> void:
	_shattered = true
	_slab_lift = (_stood.y - _flyer.position.y) / STEP
	_play(CRACK, 0.0)
	for twin: CanvasItem in _flyer.get_node(^"Copy").get_children():
		if twin.material is ShaderMaterial:
			(twin.material as ShaderMaterial).set_shader_parameter(&"hide_shadow", true)
	var at := _flyer.position + _feet - _stood
	for i in 60:
		var way := Vector2.from_angle(randf() * TAU)
		var color: Color = ROCKS.pick_random()
		_spray.emit(at + way * SLAB * randf_range(0.5, 3.5), way * randf_range(120.0, 620.0) + Vector2(0.0, -260.0), color,
			randf_range(0.5, 1.0), color, Vector2.ONE * randi_range(1, 4), 1300.0)


## The slab `lift` art pixels up, its pieces `since` seconds apart.
func _move_slab(since: float, lift: float) -> void:
	var flown: Array[Vector3] = []
	for speed in _slab_speeds:
		flown.append(Vector3(speed.x * since, speed.y * since + 0.5 * PIECE_FALL * since * since - roundf(lift), speed.z * since))
	_slab.set_shader_parameter(&"flown", flown)
	_slab.set_shader_parameter(&"side", roundf(minf(lift, SLAB_SIDE + 2.0)))
	_slab.set_shader_parameter(&"broken", smoothstep(FLOODED, FLOOD + SHATTER, _at))


## The Wanderer in the air, from the blast till the cracks take them: carried up on the slab,
## then thrown on, then hanging in the smoke that rushes past, tumbling ever slower.
func _float(real: float) -> void:
	var calm := smoothstep(0.15, FLIGHT, _air)
	if _shattered:
		_turned += real * TAU * lerpf(SPIN.x, SPIN.y, calm)
	_scroll += real * lerpf(RUSH.x, RUSH.y, calm)
	_smoke_material.set_shader_parameter(&"scroll", _scroll)
	_smoke_material.set_shader_parameter(&"time", _time)
	var start := (SLAB_SIDE + 5.0) * STEP
	var lift := lerpf(start, LEAP, ease(minf(_air / 0.3, 1.0), 0.5)) * (1.0 - smoothstep(0.35, 1.1, _air))
	var sway := Vector2(sin(_time * 2.3) * 14.0, cos(_time * 1.7) * 9.0) * calm
	_flyer.position = _stood + ((sway - Vector2(0.0, lift)) / STEP).round() * STEP
	_flyer.rotation = roundf(_turned / TAU * SPIN_STEPS) * TAU / SPIN_STEPS
	_flyer.scale = Vector2.ONE * (1.0 + 0.25 * smoothstep(0.0, 0.3, _air))
	_flyer.modulate = Color(1.15, 1.05, 0.95).lerp(Color(0.86, 0.8, 0.95), calm)


## The picture on the map, jumping by up to `shake` art pixels and drawn back to `zoom` round
## the screen's middle. While the map is still seen the camera shakes, and the picture with it.
func _place(shake: float, zoom: float) -> void:
	shake *= Settings.camera_shake_scale()
	var jump := Vector2(roundf(randf_range(-shake, shake)), roundf(randf_range(-shake, shake))) * STEP
	var player := rejection.player
	player.camera.offset = Vector2.ZERO if _is_flooded else jump
	var moved := get_viewport().get_canvas_transform() * _canvas.affine_inverse()
	if _is_flooded:
		moved = Transform2D(0.0, -jump * _canvas.get_scale()) * moved
	var middle := _screen * 0.5
	var placed := Transform2D(0.0, Vector2.ONE * zoom, 0.0, middle * (1.0 - zoom)) * moved
	_under.transform = placed
	_over.transform = placed


## The lava covers all of the map: it need not be drawn.
func _hide_map() -> void:
	for sea: StringName in [&"below", &"ground", &"smoke_shadows", &"glow"]:
		_hide(rejection.map.get(sea), &"covered", true)
	for part: StringName in [&"heat_haze", &"world_layer", &"actors", &"critters", &"embers", &"geysers", &"smoke"]:
		_hide(rejection.map.get(part), &"visible", false)
	_sparks.visible = false
	for crack in cracks:
		crack.visible = false


func _hide(node: Node, property: StringName, value: bool) -> void:
	if node != null:
		_hidden.append([node, property, node.get(property)])
		node.set(property, value)


func _play(stream: AudioStream, volume: float) -> void:
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.bus = &"SFX"
	sound.volume_db = volume
	sound.finished.connect(sound.queue_free)
	add_child(sound)
	sound.play()
