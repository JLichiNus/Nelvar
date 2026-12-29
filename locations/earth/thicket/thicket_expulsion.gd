class_name NelvarThicketExpulsion
extends NelvarExpulsion
## The giant forest tosses the Wanderer out (NelvarExpulsion, GDD §1.2): a fly agaric as big as
## the giants' roots grows under them, wherever they stand, and its cap flings them up through
## the crowns.
##
## While the reality tears, mushrooms sprout one by one all over the map (NelvarStrayMushrooms),
## ever more of them, some with the Void's light in them; spores rise off them. Only signs:
## nothing hurts, nothing is in the way.
##
## throw_out(), by its own clock (_throw()):
## - the growth (GROW): a pale egg heaves the floor up under them, its veil tears into white
##   warts, a red cap spreads and lifts them on its stem (agaric.gdshader);
## - the squat (SQUAT): the cap gives under them, the Void's veins flare in it;
## - the flight (FLIGHT): it springs, spores burst out, the floor drops away; up through the
##   gloom under the crowns and the leaves (crowns.gdshader, NelvarCrownLeaves), out over the
##   treetops into the open sky, which thickens to violet; the Void's cracks open over that,
##   and the Wanderer hangs there under them.
##
## The picture is on a screen layer over the map's: the mushroom, lying on the map as the camera
## sees it, the way up over that, the Wanderer a copy of their body. The camera itself goes up
## with them till the crowns have covered the map; from then on the map is not drawn and the
## camera is back. So little is changed outside: the Wanderer hidden, the map hidden and its
## hazards still, the camera's offset.

const AGARIC_SHADER := preload("res://locations/earth/thicket/agaric.gdshader")
const CROWNS_SHADER := preload("res://locations/earth/thicket/crowns.gdshader")
const CREEP := preload("res://assets/audio/sfx/rejection_agaric_creep.wav")
const GROWING := preload("res://assets/audio/sfx/rejection_agaric_grow.wav")
const FLINGING := preload("res://assets/audio/sfx/rejection_agaric_fling.wav")
const SPROUTING := preload("res://assets/audio/sfx/bud_grow.wav")
## Not GameSettings: the tests compile this before the autoloads exist.
const Settings := preload("res://core/game_settings.gd")
const STEP := NelvarEarthData.PIXEL

## Real seconds between two big mushrooms that are heard and felt.
const HEARD_EVERY := 0.7
## Spores rising off the mushrooms in view a second, at the rupture's start and end.
const MOTES := Vector2(3.0, 26.0)
## The mushrooms this near the agaric are flung off as it comes up, world units.
const FLUNG := 96.0

## throw_out() in real seconds.
const GROW := 0.8
const SQUAT := 0.28
const FLIGHT := 1.75
## Of the growth: the egg is out and begins to open.
const EGG := 0.36
## The agaric grown: its cap's radius, its rim's height, its dome, its stem's half-width.
const CAP := 58.0
const LIFT := 58.0
const DOME := 27.0
const STEM := 8.5
## Its view, art pixels, and its foot in it.
const VIEW := Vector2i(160, 200)
const FOOT := Vector2(80.0, 158.0)
## How much of the way up the camera goes with them while it grows.
const FOLLOW := 0.62
## Of the flight: the cap has sprung up and lets go of them.
const SPRING := 0.09
## The way up: how far, art pixels, and the seconds till it is all but over: they fly as
## thrown, slower and slower.
const CLIMB := 720.0
const CLIMB_TIME := 1.7
## The crowns begin to come down over the view this far into the climb, and end.
const CROWNS := Vector2(26.0, 470.0)
## How far ahead of the eye they are thrown, art pixels.
const LEAP := 46.0
## The tumbling, turns a second: at first, and later. It goes by whole steps of a turn.
const SPIN := Vector2(1.6, 0.14)
const SPIN_STEPS := 16
const SPRING_SHAKE := 6.0
const FLASH_TIME := 0.3
## Art pixels the picture reaches past the screen, for the shake.
const MARGIN := 10
## The crowns' dusk (canopy_shade.gdshader) that the picture begins in.
const DUSK := Color(0.58, 0.66, 0.56)

const SPORE := Color8(236, 226, 176)
const SPORE_DIM := Color8(170, 158, 104)
const EARTHS: Array[Color] = [Color8(56, 38, 26), Color8(88, 62, 40), Color8(126, 94, 60), Color8(84, 116, 46)]
const SUN := Color8(255, 248, 214)
const VOID_SPARK := Color(0.72, 0.56, 1.0)

var mushrooms: NelvarStrayMushrooms

var _data: NelvarThicketData
var _rng: RandomNumberGenerator
var _signs: NelvarRuptureSigns
var _sparks: NelvarSparks
## The mushrooms' light: over the crowns' dusk, lying on the world.
var _light: CanvasLayer
## Till a big mushroom is heard again.
var _hush := 0.0
var _time := 0.0

var _thrown := false
## Real seconds of throw_out(), and since the cap sprang (negative before it).
var _at := 0.0
var _air := -GROW - SQUAT
var _sprung := false
## They are out over the crowns, and since when, of _at.
var _is_out := false
var _out_at := 0.0
## The crowns have covered the map, it is hidden.
var _is_inside := false
## How high the eye is, art pixels, and how high it was as the cap sprang.
var _rise := 0.0
var _sprung_from := 0.0
## How far over the eye they were as it sprang, art pixels.
var _ahead := 0.0
## The canvas as the camera saw it at first, and the screen: the picture lies on that.
var _canvas := Transform2D.IDENTITY
var _screen := Vector2.ZERO
## Screen units per art pixel.
var _art := 4.0
## What lies on the map (the mushroom, the clods and the spores), what stays with the eye (the
## way up, the Wanderer).
var _under: Node2D
var _over: Node2D
var _agaric: ShaderMaterial
var _crowns_view: SubViewport
var _crowns: ShaderMaterial
var _crowns_sprite: Sprite2D
var _leaves: NelvarCrownLeaves
var _leaves_due := 0.0
var _spray: NelvarSparks
var _flash: ColorRect
var _flyer: NelvarThrownBody
var _turned := 0.0
## The light where they stood.
var _dusk := Color.WHITE


func _ready() -> void:
	name = "Agaric"
	# After the camera has moved this frame, before the map's backdrops follow it (100).
	process_priority = 50
	_data = rejection.map.get(&"data")
	var visit: NelvarVisit = rejection.map.get(&"visit")
	_rng = visit.rng("agaric") if visit != null else RandomNumberGenerator.new()
	_signs = NelvarRuptureSigns.new()
	_signs.setup(rejection, CREEP)
	add_child(_signs)
	_light = CanvasLayer.new()
	_light.name = "MushroomLight"
	_light.layer = 1
	_light.follow_viewport_enabled = true
	add_child(_light)
	_sparks = NelvarSparks.new()
	_sparks.name = "Sparks"
	_sparks.z_index = 27
	add_child(_sparks)
	if _data == null:
		return
	mushrooms = NelvarStrayMushrooms.new()
	mushrooms.name = "Mushrooms"
	mushrooms.setup(_data, rejection.map.get(&"actors"), _light, _rng)
	mushrooms.sprouted.connect(_on_sprouted)
	add_child(mushrooms)


## Freed at any moment (healed, the change failed): the map and the Wanderer are seen, the
## camera is back, the forest's hazards go on.
func _exit_tree() -> void:
	show_parts()
	var player := rejection.player
	if not _thrown or not is_instance_valid(player):
		return
	rejection.map.set_physics_process(true)
	player.visible = true
	if player.is_inside_tree():
		player.camera.offset = Vector2.ZERO


## Not from the water, nor out of Тайник's hollow: there is no way up from it. A lily pad or a
## leaf will do: the mushroom comes up through it.
func can_throw() -> bool:
	return super() and _data != null and not _data.water_at(rejection.player.global_position, _data.now) \
		and not rejection.map.get(&"inside") and not rejection.map.get(&"carried")


func _process(delta: float) -> void:
	var player := rejection.player
	if _data == null or not is_instance_valid(player):
		return
	var real := delta / maxf(Engine.time_scale, 0.001) if _thrown else delta
	_time += real
	var progress := rejection.rupture_progress()
	if _thrown:
		_throw(real)
		if _is_inside:
			return
	elif rejection.phase == NelvarRejection.Phase.RUPTURE:
		# No more of them once the Wanderer is being thrown out.
		mushrooms.progress = progress
	_hush -= real
	var view := NelvarViewRect.of(get_viewport())
	mushrooms.glow = 0.4 + 0.3 * progress + 0.3 * _signs.pulse
	mushrooms.advance(real, view)
	_breathe_spores(real, progress, view)


# --- While the reality tears ---------------------------------------------------------

## A mushroom comes up: a pinch of earth, a puff of its spores; a big one is heard and felt.
func _on_sprouted(at: Vector2, is_void: bool, is_big: bool) -> void:
	_scatter(at, 9 if is_big else 5)
	var color := VOID_SPARK if is_void else SPORE
	for i in 5 if is_big else 2:
		_sparks.emit(at + Vector2(0.0, -56.0 if is_big else -30.0), Vector2(randf_range(-22.0, 22.0), -randf_range(10.0, 34.0)),
			color, randf_range(0.7, 1.3), Color(color, 0.0))
	if is_big and _hush <= 0.0 and NelvarViewRect.of(get_viewport()).has_point(at):
		_hush = HEARD_EVERY
		_signs.kick()
		play(SPROUTING, -12.0)


func _scatter(at: Vector2, clods: int) -> void:
	for i in clods:
		_sparks.emit(at, Vector2(randf_range(-56.0, 56.0), -randf_range(40.0, 130.0)), EARTHS.pick_random(),
			randf_range(0.2, 0.45), Color(EARTHS[0], 0.0), Vector2.ONE, 420.0)


## Spores rise off the mushrooms in `view`, more and more of them, some violet.
func _breathe_spores(real: float, progress: float, view: Rect2) -> void:
	if randf() >= real * lerpf(MOTES.x, MOTES.y, progress):
		return
	var sprout := mushrooms.some_in(view)
	if sprout != null:
		var color := VOID_SPARK if sprout.glow != null else SPORE
		var top := -58.0 if sprout.is_big else -32.0
		_sparks.emit(sprout.sprite.global_position + Vector2(randf_range(-14.0, 14.0), top),
			Vector2(randf_range(-8.0, 8.0), -randf_range(16.0, 52.0)), color, randf_range(1.0, 2.0), Color(color, 0.0),
			Vector2(1.0, 1.0 if randf() < 0.7 else 2.0))


# --- The throw -----------------------------------------------------------------------

func throw_out() -> void:
	var player := rejection.player
	_thrown = true
	# A raft would drift from under them, an acorn fall, the hollow's agaric take them up itself.
	rejection.map.set_physics_process(false)
	_sparks.real_time = true
	player.camera.offset = Vector2.ZERO
	_canvas = get_viewport().get_canvas_transform()
	_screen = get_viewport().get_visible_rect().size
	_art = STEP * _canvas.get_scale().x
	_dusk = DUSK.lerp(Color.WHITE, _data.sun_at(player.global_position))
	_make_picture(player)
	for at in mushrooms.clear_round(player.global_position, FLUNG):
		_scatter(at, 8)
	play(GROWING, 0.0)
	var tween := real_tween(self)
	tween.tween_property(self, "_at", GROW + SQUAT + FLIGHT, GROW + SQUAT + FLIGHT)
	await tween.finished


## The screen layer: the mushroom on the map, the way up, the Wanderer's copy, the leaves, the
## flash.
func _make_picture(player: NelvarPlayer) -> void:
	var layer := CanvasLayer.new()
	layer.name = "Toss"
	layer.layer = NelvarRuptureSigns.VIGNETTE_LAYER
	add_child(layer)
	var salt := _rng.randf_range(0.0, 500.0)

	_under = Node2D.new()
	layer.add_child(_under)
	var foot := (player.global_position / STEP).floor()
	var view := art_view("Mushroom", VIEW, false)
	_agaric = backdrop(view, AGARIC_SHADER)
	_agaric.set_shader_parameter(&"size", Vector2(VIEW))
	_agaric.set_shader_parameter(&"center", FOOT)
	_agaric.set_shader_parameter(&"salt", salt)
	var mushroom := shown(view, _art)
	mushroom.position = _canvas * ((foot - FOOT) * STEP)
	_under.add_child(mushroom)
	var on_map := Node2D.new()
	on_map.transform = _canvas
	_under.add_child(on_map)
	_spray = NelvarSparks.new()
	_spray.name = "Spray"
	_spray.real_time = true
	on_map.add_child(_spray)

	_over = Node2D.new()
	layer.add_child(_over)
	var pixels := Vector2i((_screen / _art).ceil()) + Vector2i.ONE * MARGIN * 2
	_crowns_view = art_view("WayUp", pixels, true)
	_crowns = backdrop(_crowns_view, CROWNS_SHADER)
	_crowns.set_shader_parameter(&"size", Vector2(pixels))
	_crowns.set_shader_parameter(&"salt", salt)
	_crowns_sprite = shown(_crowns_view, _art)
	_crowns_sprite.position = -Vector2.ONE * MARGIN * _art
	_crowns_sprite.visible = false
	_over.add_child(_crowns_sprite)
	var with_them := Node2D.new()
	with_them.transform = _canvas
	_over.add_child(with_them)
	_flyer = NelvarThrownBody.of(player)
	with_them.add_child(_flyer)
	_leaves = NelvarCrownLeaves.new()
	_leaves.name = "Leaves"
	_leaves.scale = Vector2.ONE * _art
	_over.add_child(_leaves)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(SUN, 0.0)
	layer.add_child(_flash)
	_grow(0.0)


## The throw, every frame from its start on; under the Void's cracks they go on hanging there.
func _throw(real: float) -> void:
	_air = _at - GROW - SQUAT
	_agaric.set_shader_parameter(&"time", _time)
	if _air < 0.0:
		_grow(real)
	else:
		_fly(real)


## The mushroom under them grows, then squats.
func _grow(real: float) -> void:
	var out := clampf(_at / (GROW * EGG), 0.0, 1.0)
	var open := clampf((_at / GROW - EGG) / (1.0 - EGG), 0.0, 1.0)
	# It shoots up and settles with a sway.
	var risen := 1.0 - pow(1.0 - open, 3.0) * cos(open * 5.0)
	var press := ease(clampf((_at - GROW) / SQUAT, 0.0, 1.0), 0.45)
	var egg := ease(out, 0.6)
	var wide := lerpf(lerpf(9.0, 23.0, egg), CAP, risen) * (1.0 + 0.13 * press)
	var dome := lerpf(lerpf(8.0, 22.0, egg), DOME, risen) * (1.0 - 0.38 * press)
	var lift := lerpf(lerpf(-8.0, -5.0, egg), LIFT, risen) * (1.0 - 0.45 * press)
	var dent := 9.0 * press + 2.5 * open
	_set_agaric(wide, lift, dome, dent, STEM * (1.0 + 0.3 * press))
	_agaric.set_shader_parameter(&"veil", 1.0 - smoothstep(0.0, 0.75, open))
	_agaric.set_shader_parameter(&"soil", 26.0 * ease(out, 0.4))
	_agaric.set_shader_parameter(&"veins", 0.25 * open + 0.75 * press)
	var height := maxf(lift + dome - dent, 0.0)
	_agaric.set_shader_parameter(&"tint", _dusk.lerp(Color.WHITE, 0.75 * open))
	_flyer.modulate = _dusk.lerp(Color.WHITE, open)
	# The eye does not follow the cap down again: the squat is seen as one.
	_rise = maxf(_rise, height * FOLLOW)
	_ahead = roundf(height) - roundf(_rise)
	_flyer.position = _flyer.stood - Vector2(0.0, _ahead) * STEP
	if out < 1.0 or open < 0.35:
		_throw_clods(real, wide)
	if press > 0.0:
		_drip_spores(real, wide, lift)
	_place(0.8 + 1.6 * (1.0 - open) + 1.4 * press)


func _set_agaric(wide: float, lift: float, dome: float, dent: float, stem: float) -> void:
	_agaric.set_shader_parameter(&"wide", wide)
	_agaric.set_shader_parameter(&"lift", lift)
	_agaric.set_shader_parameter(&"dome", dome)
	_agaric.set_shader_parameter(&"dent", dent)
	_agaric.set_shader_parameter(&"stem", stem)


## Earth and moss flung off as it comes out of the floor.
func _throw_clods(real: float, wide: float) -> void:
	for i in int(190.0 * real + randf()):
		var way := Vector2.from_angle(randf() * TAU)
		var color: Color = EARTHS.pick_random() * _dusk
		_spray.emit(_flyer.feet + way * Vector2(1.0, 0.5) * minf(wide, 26.0) * STEP,
			Vector2(way.x * randf_range(40.0, 190.0), -randf_range(120.0, 420.0)), color, randf_range(0.35, 0.7), color,
			Vector2.ONE * randi_range(1, 3), 1300.0)


## The weight on the cap squeezes spores out from under its rim.
func _drip_spores(real: float, wide: float, lift: float) -> void:
	for i in int(260.0 * real + randf()):
		var angle := randf() * PI
		var at := _flyer.feet + Vector2(cos(angle) * wide, sin(angle) * wide * 0.5 - lift + 3.0) * STEP
		var color := VOID_SPARK if randf() < 0.4 else SPORE
		_spray.emit(at, Vector2(cos(angle) * randf_range(20.0, 90.0), randf_range(20.0, 90.0)), color, randf_range(0.3, 0.6),
			Color(color, 0.0))


## From the spring on.
func _fly(real: float) -> void:
	if not _sprung:
		_spring()
	var up := 1.0 - pow(1.0 - minf(_air / CLIMB_TIME, 1.0), 2.0)
	_rise = _sprung_from + CLIMB * up
	# The mushroom snaps up tall and thin, then wobbles back, far below by then.
	var let_go := minf(_air / SPRING, 1.0)
	var ring := exp(-maxf(_air - SPRING, 0.0) * 7.0) * cos(maxf(_air - SPRING, 0.0) * 26.0)
	var lift := lerpf(LIFT * 0.55, LIFT * (1.0 + 0.42 * ring), let_go)
	var dome := lerpf(DOME * 0.62, DOME * (1.0 + 0.5 * ring), let_go)
	if not _is_inside:
		_set_agaric(CAP * (1.0 - 0.14 * ring * let_go), lift, dome, 9.0 * (1.0 - let_go), STEM)
	_crowns.set_shader_parameter(&"rise", _rise)
	_crowns.set_shader_parameter(&"time", _time)
	_crowns.set_shader_parameter(&"deep", smoothstep(FLIGHT * 0.58, FLIGHT * 1.05, _air))
	if not _is_out and _rise >= _sprung_from + CROWNS.y - 30.0:
		_come_out()
	var flash := 0.6 * maxf(1.0 - (_at - _out_at) / FLASH_TIME, 0.0) if _is_out else 0.0
	_flash.color.a = flash * Settings.flash_scale()
	_soar(real)
	_shed_leaves(real)
	_place(SPRING_SHAKE * maxf(1.0 - _air / 0.7, 0.0) + 0.5)
	if not _is_inside and _rise - _sprung_from - CROWNS.x > _screen.y / _art + MARGIN * 3.0:
		_go_inside()


## The cap springs: they are off, spores and scraps of the veil burst out all round.
func _spring() -> void:
	_sprung = true
	_sprung_from = _rise
	_flyer.drop_shadow()
	_crowns.set_shader_parameter(&"enter", _rise + CROWNS.x)
	_crowns.set_shader_parameter(&"leave", _rise + CROWNS.y)
	_crowns_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_crowns_sprite.visible = true
	play(FLINGING, 0.0)
	var cap := _flyer.feet - Vector2(0.0, LIFT * 0.7) * STEP
	for i in 170:
		var angle := randf() * TAU
		var way := Vector2(cos(angle), sin(angle) * 0.5)
		var color := VOID_SPARK if randf() < 0.3 else (SPORE if randf() < 0.6 else SPORE_DIM)
		_spray.emit(cap + way * CAP * STEP * randf_range(0.8, 1.05), way * randf_range(120.0, 620.0) - Vector2(0.0, randf_range(0.0, 260.0)),
			color, randf_range(0.4, 0.9), Color(color, 0.0), Vector2.ONE * randi_range(1, 3), 120.0, 2.0)


## Out over the treetops, into the light, in a cloud of leaves.
func _come_out() -> void:
	_is_out = true
	_out_at = _at
	var from := _over.transform.affine_inverse() * (_canvas * _flyer.position) / _art
	for i in 46:
		var way := Vector2.from_angle(randf() * TAU)
		_leaves.add(from + way * randf_range(4.0, 34.0) + Vector2(0.0, 26.0),
			way * randf_range(30.0, 190.0) - Vector2(0.0, randf_range(40.0, 260.0)), randf() < 0.25, 0.2)


## The Wanderer in the air: thrown ahead of the eye, which catches up with them, tumbling ever
## slower, then hanging in the sky, the light going violet.
func _soar(real: float) -> void:
	var calm := smoothstep(0.15, FLIGHT, _air)
	_turned += real * TAU * lerpf(SPIN.x, SPIN.y, calm)
	var ahead := _ahead + (LEAP - _ahead) * ease(minf(_air / 0.22, 1.0), 0.4)
	ahead *= 1.0 - 0.85 * smoothstep(0.25, 1.1, _air)
	var sway := Vector2(sin(_time * 2.1) * 13.0, cos(_time * 1.6) * 8.0) * calm
	_flyer.position = _flyer.stood + ((sway - Vector2(0.0, ahead * STEP)) / STEP).round() * STEP
	_flyer.rotation = roundf(_turned / TAU * SPIN_STEPS) * TAU / SPIN_STEPS
	_flyer.scale = Vector2.ONE * (1.0 + 0.2 * smoothstep(0.0, 0.3, _air))
	var in_gloom := smoothstep(0.1, 0.3, _air) * (0.0 if _is_out else 1.0)
	_flyer.modulate = Color.WHITE.lerp(Color(0.74, 0.86, 0.72), in_gloom) \
		.lerp(Color(0.95, 0.84, 1.15), smoothstep(FLIGHT * 0.6, FLIGHT, _air))


## Leaves rushing down past while they are among the crowns.
func _shed_leaves(real: float) -> void:
	var speed := 2.0 * CLIMB / CLIMB_TIME * (1.0 - minf(_air / CLIMB_TIME, 1.0))
	if _crowns_sprite.visible and not _is_out:
		_leaves_due += real * 85.0
		while _leaves_due >= 1.0:
			_leaves_due -= 1.0
			_leaves.add(Vector2(randf() * _screen.x / _art, -8.0), Vector2(randf_range(-40.0, 40.0), speed * randf_range(0.9, 1.6)),
				randf() < 0.3, 0.12)
	_leaves.advance(real, Vector2(6.0, 14.0 + speed * 0.12), 2.6 if _is_out else 0.0, _screen.y / _art + 12.0)


## The picture on the map and on the screen, jumping by up to `shake` art pixels. While the map
## is seen the camera goes up with them and shakes, and what lies on the map with it.
func _place(shake: float) -> void:
	shake *= Settings.camera_shake_scale()
	var jump := Vector2(roundf(randf_range(-shake, shake)), roundf(randf_range(-shake, shake))) * STEP
	rejection.player.camera.offset = Vector2.ZERO if _is_inside else jump - Vector2(0.0, roundf(_rise) * STEP)
	_over.position = -jump * _canvas.get_scale()
	if not _is_inside:
		_under.transform = get_viewport().get_canvas_transform() * _canvas.affine_inverse()


## The crowns are all that is seen: neither the mushroom nor the map need be drawn.
func _go_inside() -> void:
	_is_inside = true
	rejection.player.camera.offset = Vector2.ZERO
	_under.visible = false
	(get_node(^"Mushroom") as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	for sea: StringName in [&"ground", &"shade", &"shine"]:
		hide_part(rejection.map.get(sea), &"covered", true)
	for part: StringName in [&"world_layer", &"actors", &"falling", &"ants", &"spores", &"pollen_layer", &"leaves"]:
		hide_part(rejection.map.get(part), &"visible", false)
	_light.visible = false
	_sparks.visible = false
