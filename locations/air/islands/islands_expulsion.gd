class_name NelvarIslandsExpulsion
extends NelvarExpulsion
## The islands fall, and the Wanderer with the last of them (NelvarExpulsion, GDD §1.2).
##
## While the reality tears the islands go down into the clouds one by one, the farthest from the
## Wanderer first (NelvarFallingIsland): each cracks, shakes, and sinks with all that stands on it;
## its wind currents die. Over their places there is sky: who is left there falls, the Wanderer
## too if they fly there. But never the ground under them: not the island they stand on, nor the
## ones the current carrying them joins, nor the one a fall would bring them back to; and none
## goes while they are off the ground. So theirs is the last, and the Void's cracks close in on
## them over it.
##
## throw_out(), by its own clock (_fall()):
## - the crack (SPLIT): the cracks run together under their feet, what is left of the other
##   islands goes;
## - the fall: their island breaks to pieces (NelvarIslandPieces) and they fall among them, with
##   the trees and the enemies that stood on it, toward the sea of clouds and into it
##   (cloud_fall.gdshader, wisps of it going by: cloud_rush.gdshader). The clouds thicken to
##   violet, and the Void's cracks open over that. The Vortex does not tumble: they glide.
##
## The eye falls with them: the map stands still on the screen, only what falls is moved on it,
## and the sky under it is a picture that begins as the map's own sea. All that is changed is put
## back as this goes (_exit_tree()).

const FALL_SHADER := preload("res://locations/air/islands/cloud_fall.gdshader")
const RUSH_SHADER := preload("res://locations/air/islands/cloud_rush.gdshader")
const RUMBLE := preload("res://assets/audio/sfx/rejection_islands_rumble.wav")
const DROPPING := preload("res://assets/audio/sfx/rejection_islands_drop.wav")
const BREAKING := preload("res://assets/audio/sfx/rejection_islands_break.wav")
const FALLING := preload("res://assets/audio/sfx/rejection_islands_fall.wav")
## Not GameSettings: the tests compile this before the autoloads exist.
const Settings := preload("res://core/game_settings.gd")
const STEP := NelvarPixelArt.PIXEL

## The n-th of N islands begins to shake at progress LAST * (n / N) ^ PACE: the near ones, which
## are seen, take a little longer each.
const LAST := 0.82
const PACE := 1.2
## An island farther than this from the Wanderer (its nearest shore) is not seen even zoomed out.
const SEEN := 1500.0
## An island's fall is heard from this far at most, however far it is, and this much quieter there.
const HEARD := 700.0
const FAR_DB := 13.0
## Its fall is felt from nearer than this.
const FELT := 700.0
const CURRENT_FADE := 0.6
## The Wanderer's own island cracks from this progress on, up to this much, no nearer to them
## than this at first and at the end (world units).
const CRACKS_FROM := 0.22
const CRACKS_TO := 0.72
const SPARE := Vector2(620.0, 90.0)
## Clods off the shores in view a second, at the start and at the end.
const CLODS := Vector2(6.0, 70.0)

## throw_out() in real seconds: the cracks close, then the fall.
const SPLIT := 0.7
const FALL := 1.95
## Of the fall: they are in the clouds.
const IN_CLOUDS := Vector2(0.75, 1.3)
## How near the sea comes before that.
const ZOOM := 5.0
## The tumbling, turns a second: at first, and later. It goes by whole steps of a turn.
const SPIN := Vector2(1.0, 0.16)
const SPIN_STEPS := 16
const BURST_SHAKE := 6.0
const FLASH_TIME := 0.16
## Art pixels the picture reaches past the screen, for the shake.
const MARGIN := 10
## The sky's picture lies under everything of the map, the pieces where the islands did.
const SKY_Z := -400
const PIECES_Z := -10

const EARTHS: Array[Color] = [Color("a8968c"), Color("847474"), Color("605662"), Color("7cb680")]
const PUFF := Color(0.95, 0.97, 1.0)
const SHADE := Color(0.8, 0.84, 0.93)
const VOID_SPARK := Color(0.72, 0.56, 1.0)


## What stood on the Wanderer's island, or flew over it, as it breaks.
class Rider:
	var node: Node2D
	## Its ground point, the world's art pixels, and the piece it is on.
	var at := Vector2.ZERO
	var cell := Vector2i.ZERO
	var flies := false
	## As it was: scale, position, modulate, process_mode.
	var was: Array = []


## The islands that have begun to crack or fall, id -> its picture.
var islands := {}
var pieces: NelvarIslandPieces

var _data: NelvarWorldData
var _rng: RandomNumberGenerator
var _sites := PackedByteArray()
var _sites_texture: ImageTexture
var _signs: NelvarRuptureSigns
var _sparks: NelvarSparks
## How many have been told to go, of how many.
var _begun := 0
var _total := 0
var _dropped := 0
var _time := 0.0
var _clods_due := 0.0
## The currents that died: [current, its held].
var _dead_currents: Array[Array] = []

var _thrown := false
## Real seconds of throw_out(), and since the island broke (negative before it).
var _at := 0.0
var _air := -SPLIT
var _broken := false
var _own: NelvarFallingIsland
var _riders: Array[Rider] = []
## They do not fall like a stone (the Vortex's Невесомость).
var _glides := false
## The canvas as the camera saw it at first, and the screen: the picture lies on that.
var _canvas := Transform2D.IDENTITY
var _screen := Vector2.ZERO
## The world's art pixel in the picture's corner, the Wanderer's feet on that grid.
var _base := Vector2.ZERO
var _eye := Vector2.ZERO
## The sea's pixel at the world's art pixel (0, 0).
var _sea_shift := Vector2.ZERO
var _sea_breath := 0.0
var _sky: ShaderMaterial
var _sky_sprite: Sprite2D
var _rush: ShaderMaterial
var _pieces_sprite: Sprite2D
var _under: Node2D
var _spray: NelvarSparks
var _flash: ColorRect
var _flyer: NelvarThrownBody
var _turned := 0.0


func _ready() -> void:
	name = "Collapse"
	# After the camera has moved this frame, before the map's sea follows it (100).
	process_priority = 50
	_data = rejection.map.get(&"world_data")
	var visit: NelvarVisit = rejection.map.get(&"visit")
	_rng = visit.rng("collapse") if visit != null else RandomNumberGenerator.new()
	_signs = NelvarRuptureSigns.new()
	_signs.setup(rejection, RUMBLE)
	add_child(_signs)
	_sparks = NelvarSparks.new()
	_sparks.name = "Sparks"
	_sparks.z_index = PIECES_Z + 1
	add_child(_sparks)
	if _data == null:
		return
	_sites = NelvarIslandPieces.sites(_rng)
	_sites_texture = ImageTexture.create_from_image(Image.create_from_data(NelvarIslandPieces.SITES,
		NelvarIslandPieces.SITES, false, Image.FORMAT_RGBA8, _sites))
	_total = maxi(_others().size() - 1, 0)
	(rejection.map.get(&"cloud_sea") as NelvarCloudSea).view_updated.connect(_on_sea_moved)


## Freed at any moment (healed, the change failed): the islands are back with all that stood on
## them (each picture puts its own back as it goes), the currents blow, the Wanderer is seen.
func _exit_tree() -> void:
	show_parts()
	if _data != null:
		_data.fallen.clear()
	for entry in _dead_currents:
		if is_instance_valid(entry[0]):
			var current: NelvarWindCurrent = entry[0]
			current.held = entry[1]
			current.modulate.a = 1.0
			current.visible = true
			current.process_mode = Node.PROCESS_MODE_INHERIT
	for rider in _riders:
		if is_instance_valid(rider.node):
			rider.node.scale = rider.was[0]
			rider.node.position = rider.was[1]
			rider.node.modulate = rider.was[2]
			rider.node.process_mode = rider.was[3]
	var player := rejection.player
	if not _thrown or not is_instance_valid(player):
		return
	rejection.map.set_physics_process(true)
	player.visible = true
	if player.is_inside_tree():
		player.camera.offset = Vector2.ZERO


## On an island of the map, on their own feet: not up on Тайник's upper island, nor on its plate.
func can_throw() -> bool:
	return super() and _data != null and not rejection.map.get(&"up") and not rejection.map.get(&"carried") \
		and _data.island_at(rejection.player.global_position) >= 0


func _process(delta: float) -> void:
	var player := rejection.player
	if _data == null or not is_instance_valid(player):
		return
	var real := delta / maxf(Engine.time_scale, 0.001) if _thrown else delta
	_time += real
	var progress := rejection.rupture_progress()
	if _thrown:
		_fall(real)
	elif rejection.phase == NelvarRejection.Phase.RUPTURE:
		_collapse(progress)
	var eye := NelvarViewRect.of(get_viewport()).get_center()
	for island: NelvarFallingIsland in islands.values():
		island.glow = 0.45 + 0.25 * progress + 0.3 * _signs.pulse
		island.advance(real, eye, player.global_position)
	if not _broken:
		_shed_clods(real, progress)


# --- While the reality tears ---------------------------------------------------------

## The islands go one by one; the ground the Wanderer needs stays.
func _collapse(progress: float) -> void:
	var player := rejection.player
	var kept := _kept()
	for id in kept:
		var island: NelvarFallingIsland = islands.get(id)
		if island != null and island.state == NelvarFallingIsland.State.SHAKES:
			# They came onto it: another goes in its place.
			island.calm()
			_begun -= 1
	var here := _data.island_at(player.global_position)
	if here < 0:
		return
	if progress >= CRACKS_FROM and here != _upper():
		var own := _picture(here)
		if own.is_standing():
			var late := (progress - CRACKS_FROM) / (1.0 - CRACKS_FROM)
			own.cracks = lerpf(0.2, CRACKS_TO, late)
			own.spare = lerpf(SPARE.x, SPARE.y, sqrt(late))
	for id: int in islands.keys():
		if (islands[id] as NelvarFallingIsland).ripe():
			_drop(id)
	while _begun < _total and progress >= LAST * pow(float(_begun) / _total, PACE):
		var next := _farthest(kept)
		if next < 0:
			break
		_begun += 1
		var island := _picture(next)
		island.cracks = 1.0
		island.spare = 0.0
		island.shake()


## The ground the Wanderer needs: what they stand on, what they are carried between, where a
## fall brings them back; up on Тайник's upper island, the hub too (the way down is to it).
func _kept() -> Array[int]:
	var map := rejection.map
	var kept: Array[int] = [_data.island_at(rejection.player.global_position)]
	var riding: NelvarWindCurrent = map.get(&"riding")
	if riding != null:
		kept.append_array([riding.island_a, riding.island_b])
	var guard: RefCounted = map.get(&"guard")
	if guard != null and (kept[0] < 0 or rejection.player.is_airborne() or guard.call(&"is_down")):
		kept.append(_data.island_at(guard.get(&"safe_position")))
	if map.get(&"up") or map.get(&"carried"):
		kept.append(_data.cache.hub)
	return kept


## Тайник's upper island: seen only from up there, it never falls.
func _upper() -> int:
	return _data.cache.sky if _data.cache != null else -1


## The islands that can still go.
func _others() -> Array[int]:
	var found: Array[int] = []
	for island in _data.islands:
		var begun: NelvarFallingIsland = islands.get(island.id)
		if island.id != _upper() and (begun == null or begun.state == NelvarFallingIsland.State.STANDS):
			found.append(island.id)
	return found


## How far its nearest shore is from the Wanderer, about.
func _distance(id: int) -> float:
	var island := _data.islands[id]
	return maxf(island.center.distance_to(rejection.player.global_position) - island.radius, 0.0)


func _farthest(kept: Array[int]) -> int:
	var best := -1
	var far := -1.0
	for id in _others():
		if not kept.has(id) and _distance(id) > far:
			far = _distance(id)
			best = id
	return best


## The island's picture in place of the map's.
func _picture(id: int) -> NelvarFallingIsland:
	if not islands.has(id):
		var island := NelvarFallingIsland.new()
		island.setup(rejection.map, id, _sites_texture if _distance(id) < SEEN else null)
		islands[id] = island
		add_child(island)
		if _distance(id) < FELT:
			_signs.kick()
	return islands[id]


## The island goes down: there is sky from now on, its currents die, who is on it falls.
func _drop(id: int) -> void:
	var island := _picture(id)
	_dropped += 1
	island.drop(_dropped)
	_data.fallen[id] = true
	var far := _distance(id)
	var feet := rejection.player.global_position
	var share := clampf(far / SEEN, 0.0, 1.0)
	NelvarOneShotSound.play(self, DROPPING, feet + (_data.islands[id].center - feet).limit_length(HEARD),
		-FAR_DB * share, randf_range(0.85, 1.05) - 0.2 * share)
	if far < FELT:
		_signs.kick()
		_crumble(id, 26)
	for current: NelvarWindCurrent in rejection.map.get(&"currents"):
		if (current.island_a == id or current.island_b == id) \
				and not _dead_currents.any(func(entry: Array) -> bool: return entry[0] == current):
			_kill(current)


func _kill(current: NelvarWindCurrent) -> void:
	_dead_currents.append([current, current.held])
	current.held = true
	var fade := create_tween()
	fade.tween_property(current, "modulate:a", 0.0, CURRENT_FADE)
	fade.tween_callback(func() -> void:
		current.visible = false
		current.process_mode = Node.PROCESS_MODE_DISABLED)


## Clods break off the shores in view, ever more of them.
func _shed_clods(real: float, progress: float) -> void:
	_clods_due += real * lerpf(CLODS.x, CLODS.y, progress * progress)
	var view := NelvarViewRect.of(get_viewport())
	while _clods_due >= 1.0:
		_clods_due -= 1.0
		for i in 4:
			var island: NelvarWorldData.Island = _data.islands.pick_random()
			if island.bounds.intersects(view) and not _data.fallen.has(island.id) and island.id != _upper():
				_clod(island, view)
				break


func _crumble(id: int, count: int) -> void:
	var view := NelvarViewRect.of(get_viewport())
	for i in count:
		_clod(_data.islands[id], view)


func _clod(island: NelvarWorldData.Island, view: Rect2) -> void:
	for i in 8:
		var k := randi_range(0, island.polygon.size() - 1)
		var at := island.polygon[k].lerp(island.polygon[(k + 1) % island.polygon.size()], randf())
		if view.has_point(at):
			var out := island.center.direction_to(at)
			var color: Color = EARTHS.pick_random()
			_sparks.emit(at + out * STEP, out * randf_range(10.0, 60.0) + Vector2(0.0, randf_range(-50.0, 10.0)), color,
				randf_range(0.6, 1.1), Color(PUFF, 0.0), Vector2.ONE * (2.0 if randf() < 0.35 else 1.0), 340.0)
			return


# --- The fall ------------------------------------------------------------------------

func throw_out() -> void:
	var player := rejection.player
	_thrown = true
	# The map would find sky under the Wanderer, and carry them, meanwhile.
	rejection.map.set_physics_process(false)
	_glides = not player.falls_hurt
	_sparks.real_time = true
	player.camera.offset = Vector2.ZERO
	_canvas = get_viewport().get_canvas_transform()
	_screen = get_viewport().get_visible_rect().size
	_own = _picture(_data.island_at(player.global_position))
	_own.calm()
	_own.cracks = 1.0
	_drop_others()
	_make_picture(player)
	play(BREAKING, 0.0)
	var tween := real_tween(self)
	tween.tween_property(self, "_at", SPLIT + FALL, SPLIT + FALL)
	await tween.finished
	# The Void's cracks shake the camera from now on.
	player.camera.offset = Vector2.ZERO


## Thrown out before all of them have gone (the console; one they were just carried from): those
## in view go now, the rest are not seen again.
func _drop_others() -> void:
	var view := NelvarViewRect.of(get_viewport()).grow(200.0)
	for island in _data.islands:
		if island.id == _own.id or island.id == _upper() or _data.fallen.has(island.id):
			continue
		if island.bounds.intersects(view):
			_drop(island.id)
		else:
			_data.fallen[island.id] = true
	for current: NelvarWindCurrent in rejection.map.get(&"currents"):
		if not _dead_currents.any(func(entry: Array) -> bool: return entry[0] == current):
			_kill(current)


## Under the map the sky, on it the pieces; on a screen layer the wisps, the Wanderer's copy, the
## spray, the flash.
func _make_picture(player: NelvarPlayer) -> void:
	var art := STEP * _canvas.get_scale().x
	_eye = (player.global_position / STEP).floor()
	_base = (_canvas.affine_inverse() * Vector2.ZERO / STEP).floor() - Vector2.ONE * MARGIN
	var pixels := Vector2i((_screen / art).ceil()) + Vector2i.ONE * (MARGIN * 2 + 1)
	var salt := _rng.randf_range(0.0, 500.0)

	var sky_view := art_view("Sky", pixels, false)
	_sky = backdrop(sky_view, FALL_SHADER)
	_sky_sprite = shown(sky_view, STEP)
	_sky_sprite.position = _base * STEP
	_sky_sprite.z_index = SKY_Z
	add_child(_sky_sprite)

	var pieces_view := art_view("Pieces", pixels, true)
	pieces = NelvarIslandPieces.new()
	pieces.position = -_base
	pieces.setup(_own, _sites, Rect2(_base, Vector2(pixels)), _eye)
	pieces_view.add_child(pieces)
	_pieces_sprite = shown(pieces_view, STEP)
	_pieces_sprite.position = _base * STEP
	_pieces_sprite.z_index = PIECES_Z
	_pieces_sprite.visible = false
	add_child(_pieces_sprite)

	var layer := CanvasLayer.new()
	layer.name = "Fall"
	layer.layer = NelvarRuptureSigns.VIGNETTE_LAYER
	add_child(layer)
	_under = Node2D.new()
	layer.add_child(_under)
	var rush_view := art_view("Wisps", pixels, false)
	_rush = backdrop(rush_view, RUSH_SHADER)
	var wisps := shown(rush_view, STEP)
	wisps.position = _base * STEP
	_under.add_child(wisps)
	for made: ShaderMaterial in [_sky, _rush]:
		made.set_shader_parameter(&"view_size", Vector2(pixels))
		made.set_shader_parameter(&"eye", _eye - _base)
		made.set_shader_parameter(&"salt", salt)
	_flyer = NelvarThrownBody.of(player)
	_under.add_child(_flyer)
	_spray = NelvarSparks.new()
	_spray.name = "Spray"
	_spray.real_time = true
	_under.add_child(_spray)
	_under.transform = _canvas

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(VOID_SPARK, 0.0)
	layer.add_child(_flash)
	hide_part(rejection.map.get(&"cloud_sea"), &"covered", true)
	_show_sky(1.0, 0.0, 0.0)


## The throw, every frame from its start on; under the Void's cracks it goes on.
func _fall(real: float) -> void:
	_air = _at - SPLIT
	if _air < 0.0:
		_own.spare = SPARE.y * (1.0 - smoothstep(0.0, SPLIT * 0.75, _at))
		_show_sky(1.0, 0.0, 0.0)
		_place(1.0 + 2.2 * _at / SPLIT)
		return
	if not _broken:
		_break()
	var inside := smoothstep(IN_CLOUDS.x, IN_CLOUDS.y, _air)
	var deep := smoothstep(FALL * 0.52, FALL * 1.02, _air)
	# Nearer and nearer, as a fall is.
	var way := minf(_air / IN_CLOUDS.y, 1.0)
	_show_sky(1.0 / (1.0 - (1.0 - 1.0 / ZOOM) * pow(way, 1.5)), inside, deep)
	pieces.advance(real, 0.4 + 0.6 * maxf(1.0 - _air / 0.6, 0.0), deep)
	_carry_riders(real, deep)
	_tumble(real)
	_blow_past(real, deep)
	_flash.color.a = 0.5 * Settings.flash_scale() * maxf(1.0 - _air / FLASH_TIME, 0.0)
	_place(BURST_SHAKE * maxf(1.0 - _air / 0.6, 0.0) + 0.6)


func _show_sky(zoom: float, inside: float, deep: float) -> void:
	_sky.set_shader_parameter(&"sea", _base + _sea_shift)
	_sky.set_shader_parameter(&"breath_time", _sea_breath)
	_sky.set_shader_parameter(&"zoom", zoom)
	_sky.set_shader_parameter(&"inside", inside)
	_sky.set_shader_parameter(&"deep", deep)
	_sky.set_shader_parameter(&"time", _time)
	var rush := maxf(_air, 0.0) * 0.62
	_sky.set_shader_parameter(&"rush", rush)
	_rush.set_shader_parameter(&"rush", rush)
	_rush.set_shader_parameter(&"amount", smoothstep(0.1, 0.8, _air) * (1.0 - 0.45 * deep))
	_rush.set_shader_parameter(&"deep", deep)


func _on_sea_moved(shift: Vector2, breath: float) -> void:
	_sea_shift = shift
	_sea_breath = breath


## The island breaks under them.
func _break() -> void:
	_broken = true
	_pick_riders()
	_flyer.drop_shadow()
	_own.visible = false
	(get_node(^"Pieces") as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_pieces_sprite.visible = true
	_leave_only_riders()
	play(FALLING, -1.0)
	for i in 120:
		var way := Vector2.from_angle(randf() * TAU)
		var far := randf_range(10.0, 420.0)
		var color: Color = EARTHS.pick_random()
		_spray.emit(_flyer.feet + way * far, way * randf_range(60.0, 360.0) - Vector2(0.0, randf_range(0.0, 260.0)), color,
			randf_range(0.35, 0.85), Color(color, 0.0), Vector2.ONE * randi_range(1, 3), 500.0)
	for i in 36:
		_spray.emit(_flyer.feet + Vector2.from_angle(randf() * TAU) * randf_range(0.0, 380.0),
			Vector2(0.0, -randf_range(120.0, 460.0)), VOID_SPARK, randf_range(0.4, 0.8), Color(VOID_SPARK, 0.0), Vector2(1.0, 3.0))


## What is in view goes with the piece it is on; what flies stays up there.
func _pick_riders() -> void:
	var view := NelvarViewRect.of(get_viewport()).grow(260.0)
	var found := rejection.map.call(&"standing_on", _own.id) as Array[Node2D]
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if node is Node2D and rejection.map.is_ancestor_of(node):
			found.append(node)
	for node in found:
		if not view.has_point(node.global_position):
			continue
		var rider := Rider.new()
		rider.node = node
		rider.at = node.global_position / STEP
		rider.cell = NelvarIslandPieces.cell_at(_sites, rider.at)
		rider.flies = node is NelvarEnemy and ((node as NelvarEnemy).is_airborne() or _data.island_at(node.global_position) != _own.id)
		rider.was = [node.scale, node.position, node.modulate, node.process_mode]
		node.process_mode = Node.PROCESS_MODE_DISABLED
		_riders.append(rider)


func _carry_riders(_real: float, deep: float) -> void:
	for rider in _riders:
		if not is_instance_valid(rider.node):
			continue
		var place: Vector4
		if rider.flies:
			# The eye falls away from under it.
			var near := 1.0 + 2.4 * _air * _air
			var at := _eye + (rider.at - _eye) * near - Vector2(0.0, 60.0 * _air * _air)
			place = Vector4(at.x, at.y, near, smoothstep(0.35, 0.75, _air))
		else:
			place = pieces.place(rider.at, rider.cell)
		var tint: Color = (rider.was[2] as Color).lerp(Color(0.86, 0.9, 1.0).lerp(Color(0.6, 0.45, 0.95), deep), place.w)
		tint.a *= 1.0 - smoothstep(0.55, 0.85, place.w)
		rider.node.global_position = Vector2(place.x, place.y).round() * STEP
		rider.node.scale = (rider.was[0] as Vector2) * place.z
		rider.node.modulate = tint


## Nothing else of the map is seen from now on: not the shots in the air, nor what lay on the
## ground.
func _leave_only_riders() -> void:
	var kept := {}
	for rider in _riders:
		kept[rider.node] = true
	var map := rejection.map
	var actors: Node = map.get(&"actors")
	var spawner: Node = map.get(&"enemy_spawner")
	for parent: Node in [map, actors, spawner]:
		if parent == null:
			continue
		for child in parent.get_children():
			if child is CanvasItem and (child as CanvasItem).visible and child != self and child != actors and child != spawner \
					and not kept.has(child) and child != rejection.player:
				hide_part(child, &"visible", false)
	_sparks.visible = false


## The Wanderer falling: away from the eye at first, till it catches up, tumbling ever slower,
## the light going violet. One who glides only sways.
func _tumble(real: float) -> void:
	var calm := smoothstep(0.1, FALL, _air)
	if not _glides:
		_turned += real * TAU * lerpf(SPIN.x, SPIN.y, calm)
	var dip := smoothstep(0.0, 0.2, _air) * (1.0 - smoothstep(0.3, 1.0, _air))
	var reach := 26.0 if _glides else 12.0
	var sway := Vector2(sin(_time * 2.1) * reach, cos(_time * 1.6) * 8.0) * calm
	_flyer.position = _flyer.stood + ((sway + Vector2(0.0, 34.0 * dip)) / STEP).round() * STEP
	_flyer.rotation = roundf(_turned / TAU * SPIN_STEPS) * TAU / SPIN_STEPS if not _glides else sin(_time * 2.1 + 0.6) * 0.16 * calm
	_flyer.scale = Vector2.ONE * (1.0 - 0.2 * dip + 0.15 * calm)
	_flyer.modulate = Color.WHITE.lerp(Color(0.92, 0.84, 1.15), smoothstep(FALL * 0.55, FALL, _air))


## Crumbs of the island and shreds of cloud left behind: they fly out past the eye.
func _blow_past(real: float, deep: float) -> void:
	var rate := 110.0 * smoothstep(0.1, 0.7, _air)
	for i in int(rate * real + randf()):
		var way := Vector2.from_angle(randf() * TAU)
		var from := way * randf_range(50.0, 280.0)
		var color := VOID_SPARK if randf() < 0.15 + 0.5 * deep else (EARTHS.pick_random() as Color if randf() < 0.3 else (PUFF if randf() < 0.5 else SHADE))
		_spray.emit(_flyer.stood + from, way * (160.0 + from.length() * 3.6), color, randf_range(0.2, 0.45), Color(color, 0.0),
			Vector2.ONE * (2.0 if randf() < 0.25 else 1.0))


## The camera jumps by up to `shake` art pixels, the picture on the screen with it. Not once the
## throw is over: the Void's cracks shake it then.
func _place(shake: float) -> void:
	shake *= Settings.camera_shake_scale()
	if _at < SPLIT + FALL:
		rejection.player.camera.offset = Vector2(roundf(randf_range(-shake, shake)), roundf(randf_range(-shake, shake))) * STEP
	_under.transform = get_viewport().get_canvas_transform()
