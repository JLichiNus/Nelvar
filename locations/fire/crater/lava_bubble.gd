class_name NelvarLavaBubble
extends Node2D
## A lava bubble of the volcano (NelvarCraterData.Bubble, GDD §3.9): a lobed hump of cooled crust
## plates (as the floes are, each plate its own facet, a little above or below the next) on
## the rim's shore or at a broad floe's edge right by the lava, hollow under its roof. On a floe
## the map moves it with the floe (its spec's points are where they are while the floe rests:
## shift() is how far it has gone). One of the map's bubbles hides
## Тайник, the rest are empty; they look alike but for three signs: ash lies grey on an empty
## one in broad drifts and melts on the real one (dark wet crust, thin steam rises off it); the
## light in the cracks between its plates is a
## steady red on an empty one and golden, flickering, on the real one; ember grass comes up
## at the real one's foot (the generator plants it: NelvarCraterCacheStage._sprouts()). Each
## empty one lacks one or two of them.
##
## It is solid for every way of moving (a body on the World layer: the walk, the throw, the
## flight and the dash), and nothing the Wanderer does breaks it: a shot or a blow rings off it
## with sparks (an area on the Enemies layer over it, as the player's shots and waves are
## areas and miss static bodies). Only the Fire Shark's fire opens it, through its three
## seams — lens-shaped splits across its foot, red-hot inside, their lips swollen, a warm haze
## round them and lava drooling out at the ground:
## - the shore seam by the lava: a shark's lunge passing over it (ram_point()) slams into the
##   crust there instead of biting (NelvarShark), and the seam burns through;
## - the two far seams: a shark's clot falling on one (catch_magma(), NelvarMagmaSpit) burns
##   it through, and no lava is left there.
## A burnt seam goes black (embers die in it) and a crack runs from it up the roof. All three burnt, the bubble
## hums HUM_TIME, then its roof falls in, dust and sparks: what is left is its flat base,
## level with the ground (a rim of broken crust, a floor of dark plates, the roof's rubble on
## it), nothing in the way: one walks in from any side. The real one shows what it hid
## (`opened`: the map lets out the tree, the Источник and the Линьки); an empty one bursts in a
## fountain of lava instead — fresh lava round it, a blow to whoever stands there.
##
## For NelvarCache (`gate`, the console): is_dead() once open, health_share() the share of the
## seams still whole, thaw() brings the roof down at once, solve() burns the seams.

signal opened

enum State { SEALED, HUMMING, OPEN }

const STEP := NelvarFireData.PIXEL
const SHORE := NelvarCraterData.Bubble.Seam.SHORE
## A lunge passing this near the shore seam slams into it; a clot falling this near a far seam
## burns it (a seam's mouth is about 72 long, 24 wide).
const SEAM_HIT := 36.0
const SEAM_CATCH := 40.0
## A seam's mouth: its middle this far in from the foot; half its length and width (art pixels).
const MOUTH_IN := 3.5
const MOUTH := Vector2(9.0, 3.0)
## The roof's plates: how many art pixels across; how far one stands above or below the next.
const PLATE := 8.0
const PLATE_STEP := 6.0
## Of the borders between plates this share glows (none near the foot).
const GLOWING := 0.14
## The roof hums this long once the last seam burns, then falls.
const HUM_TIME := 1.5
## A burnt seam's crack runs up the roof this long.
const CRACK_TIME := 0.7
## Drawn and animated only while the player is this near; its art made this near, a little
## each frame (no more than BAKE_BUDGET microseconds of it; what is left at once by NEAR).
const NEAR := 1100.0
const BAKE_NEAR := 1500.0
const BAKE_BUDGET := 3000
## A preview's: beside the game being played, and there are several bubbles.
const HELD_BUDGET := 1000
## A blow rings off it no more often than this.
const CLANG_GAP := 0.15
## An empty one's fountain: blots of lava round it, their warning and blow.
const FOUNTAIN_BLOTS := 7
const FOUNTAIN_WARN := 0.45
const FOUNTAIN_DAMAGE := 12.0
const FOUNTAIN_GROUP := &"bubble_lava"
const OUTLINE := Color8(14, 8, 10)
## Crust from the dark seam to the sunlit edge; ash; ash melting (wet crust, its glint); a
## seam's swollen lips.
const CRUST: Array[Color] = [Color8(22, 14, 17), Color8(42, 25, 26), Color8(62, 37, 34), Color8(86, 53, 45),
	Color8(112, 73, 59), Color8(140, 98, 78)]
const ASH: Array[Color] = [Color8(80, 74, 77), Color8(106, 99, 99), Color8(134, 126, 121), Color8(164, 156, 146)]
const WET := Color8(44, 34, 40)
const WET_LIT := Color8(60, 48, 54)
const GLOSS := Color8(120, 100, 104)
const LIP_LIT := Color8(150, 74, 46)
const LIP_DARK := Color8(70, 30, 26)
const DROOL_CRUST := Color8(40, 22, 22)
const LIGHT := Vector3(-0.5, -0.6, 0.62)
const BAYER: Array[int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
## The base left once the roof is down: its sooty floor; an ember still in a border of it.
const FLOOR: Array[Color] = [Color8(24, 16, 18), Color8(34, 24, 25), Color8(46, 33, 32), Color8(60, 43, 40)]
const EMBER := Color8(118, 38, 24)
const CRACK_DARK := Color8(30, 10, 10)
const LAVA_EDGE := Color8(176, 54, 28)
const RED := Color8(200, 58, 30)
const RED_CORE := Color8(232, 86, 40)
const GOLD: Array[Color] = [Color8(214, 120, 40), Color8(250, 176, 70), Color8(255, 222, 130)]
const SEAM_HOT: Array[Color] = [Color8(255, 150, 60), Color8(255, 214, 120), Color8(255, 244, 196)]
const BURNT := Color8(16, 10, 10)
const STEAM := Color(0.9, 0.88, 0.86, 0.7)
const SPARK := Color8(255, 210, 120)
const DUST := Color8(96, 82, 76)
const CLANG := preload("res://assets/audio/sfx/shield_clang.tres")
const BURN_SOUND := preload("res://assets/audio/sfx/giant_hiss.tres")
const RUMBLE := preload("res://assets/audio/sfx/giant_rumble.wav")
const COLLAPSE := preload("res://assets/audio/sfx/beast_crash.tres")
const FOUNTAIN_SOUND := preload("res://assets/audio/sfx/magma_splat.tres")

var spec: NelvarCraterData.Bubble
## The map's lava (its lake for the shore's glow), its splashes (an empty one's fountain), its
## sparks and smoke (null in a bare scene).
var crater: NelvarCraterData
var splashes: NelvarLavaSplashes
var embers: NelvarEmbers
var smoke: NelvarSmoke
## A preview's (NelvarVisit.preview): nothing opens it until release().
var held := false
var state := State.SEALED
var burnt: Array[bool] = [false, false, false]
## The empty bubbles (on the real one, for the console's /cache).
var others: Array[NelvarLavaBubble] = []

var _time := 0.0
var _hum := 0.0
var _gap := 0.0
var _steam := 0.0
var _spark := 0.0
var _phases := Vector3.ZERO
var _origin := Vector2.ZERO
var _sprite: Sprite2D
var _body: StaticBody2D
var _hit: HitArea
var _rumble: AudioStreamPlayer2D
var _baked := -1
## The bake under way (null when none is): its image, its step (Bake: the base's floor once
## the roof is down, else the roof), the next column or row, what glows so far, the image's
## bytes and the pixels to outline while it outlines.
enum Bake { FLOOR, SURFACE, OUTLINE }
var _canvas: Image
var _step := Bake.SURFACE
var _column := 0
var _bytes := PackedByteArray()
var _edge := PackedInt32Array()
var _glow := {}
var _seen_mouths: Array[Dictionary] = []
## The base left once the roof is down, baked while it hums (null till then).
var _open_texture: Texture2D
## Per seam: its glowing mouth (cells, as seen), the crack it sends up the roof once burnt, how
## far that crack has run (0..1).
var _slits: Array[PackedVector2Array] = []
var _runs: Array[PackedVector2Array] = []
var _run := PackedFloat32Array([0.0, 0.0, 0.0])
## The glowing borders between the roof's plates (cells, as seen) and a phase per cell.
var _cracks := PackedVector2Array()
var _crack_phase := PackedFloat32Array()
## Per seam: its mouth's middle (local) and the way out of the bubble there, the warm haze round
## it and the lava it drools on the ground (cells).
var _mouths: Array[Vector2] = []
var _outs: Array[Vector2] = []
var _halos: Array[PackedVector2Array] = []
var _drools: Array[PackedVector2Array] = []
## The plates' pattern's own offset; each plate's facet by its id (made as first needed).
var _salt := 0
var _facets := {}
## The last _voronoi(): the distance to the border with the next plate (art pixels), the two
## plates' ids (0..1), the nearest one's middle (art pixels). What the last _paint() drew: 0
## crust, 1 a glowing border, 2 + i seam i's mouth.
var _v_gap := 0.0
var _v_id := 0.0
var _v_id2 := 0.0
var _v_site := Vector2.ZERO
var _kind := 0


func setup(bubble: NelvarCraterData.Bubble, map_data: NelvarCraterData) -> void:
	spec = bubble
	crater = map_data
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed
	_phases = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	_salt = spec.appearance_seed % 4096
	_facets.clear()
	_mouths.clear()
	_outs.clear()
	for seam in spec.seams:
		var out := (seam - spec.center).normalized()
		_outs.append(out)
		_mouths.append(out * (spec.radius_at(out.angle()) - MOUTH_IN * STEP))
	var reach := ceilf((spec.largest() + 8.0) / STEP) * STEP
	_origin = Vector2(-reach, -reach - ceilf((spec.height + 8.0) / STEP) * STEP)
	_slits.clear()
	_runs.clear()
	_halos.clear()
	_drools.clear()
	for i in spec.seams.size():
		_slits.append(PackedVector2Array())
		_runs.append(_run_line(rng, spec.seams[i] - spec.center))
		_halos.append(_halo(i))
		_drools.append(_drool(i))
	_cracks.clear()
	_crack_phase.clear()


func _ready() -> void:
	add_to_group(&"shark_rams")
	add_to_group(&"magma_catchers")
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.position = _origin
	_sprite.scale = Vector2(STEP, STEP)
	_sprite.show_behind_parent = true
	add_child(_sprite)
	_body = StaticBody2D.new()
	_body.collision_layer = NelvarObstacle.WORLD_LAYER
	_body.collision_mask = 0
	add_child(_body)
	_hit = HitArea.new()
	_hit.collision_layer = NelvarEnemyHurtbox.LAYER
	_hit.collision_mask = 0
	_hit.monitoring = false
	_hit.bubble = self
	add_child(_hit)
	_shape_collision()
	_rumble = AudioStreamPlayer2D.new()
	var loop := RUMBLE.duplicate() as AudioStreamWAV
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = loop.data.size() / 2
	_rumble.stream = loop
	_rumble.bus = &"SFX"
	_rumble.max_distance = 900.0
	add_child(_rumble)


## What the player's attacks hit: it hands every hit to the bubble (it rings off).
class HitArea extends Area2D:
	var bubble: Node

	func take_damage(amount: float, from: Vector2 = Vector2.INF) -> void:
		if is_instance_valid(bubble):
			bubble.call(&"take_damage", amount, from)

	func is_dead() -> bool:
		return false


## The preview became the map played.
func release() -> void:
	held = false


## A preview's, near enough to the start to be seen through the Rejection's cracks, its art
## not all there yet (the map's is_painting()).
func is_baking() -> bool:
	return held and _baked < 0 and _start_distance() < BAKE_NEAR


## A little more of it; the map, standing still, calls it every frame (paint_on()).
func bake_on() -> void:
	_bake(HELD_BUDGET)


func _start_distance() -> float:
	return crater.spawn_position.distance_to(spec.center)


# --- Where it is -----------------------------------------------------------------------

## How far it stands from its spec's place: the swell's sway of its floe (zero on the rim).
func shift() -> Vector2:
	return (global_position if is_inside_tree() else position) - spec.center


## The lava a Fire Shark comes up in by the shore seam, where it is now.
func shore_lava() -> Vector2:
	return spec.shore_lava + shift()


# --- What opens it ---------------------------------------------------------------------

## Where a Fire Shark's lunge from `from` to `to` slams into the shore seam (the nearest point
## of the way to it), or Vector2.INF when it passes it by or the seam is burnt already.
func ram_point(from: Vector2, to: Vector2) -> Vector2:
	if held or state != State.SEALED or burnt[SHORE]:
		return Vector2.INF
	var seam := spec.seams[SHORE] + shift()
	var near := Geometry2D.get_closest_point_to_segment(seam, from, to)
	return near if near.distance_to(seam) <= SEAM_HIT else Vector2.INF


## The shark's head hit the crust at `at`: the shore seam burns through.
func rammed(_at: Vector2) -> void:
	if not held and state == State.SEALED and not burnt[SHORE]:
		burn(SHORE)


## A clot of magma fell at `at`: on a far seam it burns it through (true: no lava is left).
func catch_magma(at: Vector2, _radius: float) -> bool:
	if held or state != State.SEALED:
		return false
	for i in range(1, spec.seams.size()):
		if not burnt[i] and at.distance_to(spec.seams[i] + shift()) <= SEAM_CATCH:
			burn(i)
			return true
	return false


## Seam `index` burns through: it goes black, a crack runs up the roof from it. The last one
## starts the hum.
func burn(index: int) -> void:
	if burnt[index] or state != State.SEALED:
		return
	burnt[index] = true
	var at := spec.seams[index] + shift()
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), BURN_SOUND, at, -2.0, randf_range(0.9, 1.05), 0.0)
		NelvarPixelBurst.spawn(get_parent(), at + Vector2.UP * 10.0, SPARK, 8, Vector2(50.0, 130.0), 0.6, 60.0, 220.0)
	if embers != null:
		embers.burst(at, 10, 1.1)
	if smoke != null:
		smoke.puff(at + Vector2.UP * 16.0, 2)
	if seams_left() == 0:
		state = State.HUMMING
		_hum = HUM_TIME
		if is_inside_tree():
			_rumble.volume_db = -4.0
			_rumble.play()
	queue_redraw()


func seams_left() -> int:
	return burnt.count(false)


# --- For NelvarCache and the console ------------------------------------------------------

func is_dead() -> bool:
	return state == State.OPEN


func health_share() -> float:
	return seams_left() / 3.0


func state_text() -> String:
	if state == State.HUMMING:
		return "швы прожжены, крыша вот-вот обвалится"
	return "корка цела, целых швов: %d из 3 (%s)" % [seams_left(), ", ".join(_whole_seams())]


func solved_text() -> String:
	return "Швы прожжены: крыша сейчас обвалится."


## The seams still whole, by name.
func _whole_seams() -> PackedStringArray:
	var names := PackedStringArray()
	for i in burnt.size():
		if not burnt[i]:
			names.append("береговой" if i == SHORE else "дальний")
	return names


## The console's /cache: a line for each empty bubble — where, which signs it has, whether open.
func details() -> PackedStringArray:
	var lines := PackedStringArray()
	lines.append("Настоящий пузырь: %s (%s)." % [NelvarCommandTree.point(spec.center), _signs_text(spec)])
	for other in others:
		if is_instance_valid(other):
			lines.append("Ложный пузырь: %s (%s)%s." % [NelvarCommandTree.point(other.spec.center),
				_signs_text(other.spec), ", вскрыт" if other.is_dead() else ", швов цело %d" % other.seams_left()])
	return lines


static func _signs_text(bubble: NelvarCraterData.Bubble) -> String:
	var parts := PackedStringArray()
	parts.append("пепел тает" if bubble.thaw else "пепел лежит")
	parts.append("свет золотой" if bubble.gold else "свет красный")
	parts.append("ростки есть" if bubble.sprouts else "ростков нет")
	return ", ".join(parts)


## The console's /cache solve: every seam burns (the roof then falls as in play).
func solve() -> void:
	for i in burnt.size():
		burn(i)


## The console's /cache open: the roof falls now.
func thaw() -> void:
	if state == State.OPEN:
		return
	for i in burnt.size():
		burnt[i] = true
	_collapse()


# --- The roof falls -----------------------------------------------------------------------

func _collapse() -> void:
	state = State.OPEN
	_hum = 0.0
	_rumble.stop()
	_shape_collision()
	if _open_texture != null:
		_sprite.texture = _open_texture
		_open_texture = null
		_baked = state
	else:
		_baked = -1
		_canvas = null
		_bake()
	var center := global_position
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), COLLAPSE, center, 0.0, 0.8, 0.0)
		var reach := spec.smallest()
		for i in 14:
			var at := center + Vector2.from_angle(TAU * i / 14.0) * reach * randf_range(0.3, 0.95)
			NelvarPixelBurst.spawn(get_parent(), at + Vector2.UP * 8.0, DUST, 5, Vector2(30.0, 90.0), 0.9, 80.0, 120.0)
	if smoke != null:
		for i in 8:
			smoke.puff(center + Vector2.from_angle(TAU * i / 8.0) * spec.smallest() * 0.6, 3)
	if embers != null:
		embers.burst(center, 30 if spec.real else 16, 1.6)
	if not spec.real:
		_fountain()
	opened.emit()
	queue_redraw()


## An empty bubble bursts: a fountain of lava, blots of fresh lava round it and in it.
func _fountain() -> void:
	var center := global_position
	if is_inside_tree():
		NelvarOneShotSound.play(get_parent(), FOUNTAIN_SOUND, center, 2.0, 0.7, 0.0)
		NelvarPixelBurst.spawn(get_parent(), center + Vector2.UP * 20.0, RED_CORE, 24, Vector2(120.0, 280.0), 1.1, 50.0, 360.0)
	if embers != null:
		embers.flame(center, 10, spec.smallest() * 0.5)
	if splashes == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed + 7
	for i in FOUNTAIN_BLOTS:
		var angle := TAU * (i + rng.randf_range(-0.3, 0.3)) / FOUNTAIN_BLOTS
		var at := center + Vector2.from_angle(angle) * spec.radius_at(angle) * rng.randf_range(0.2, 1.15)
		splashes.add_blot(at, rng.randf_range(34.0, 46.0), FOUNTAIN_WARN + rng.randf() * 0.25, self,
			FOUNTAIN_DAMAGE, FOUNTAIN_GROUP, FOUNTAIN_BLOTS + 1)


## Its body and the area its hits land on: its outline while the roof stands; none once it is
## down (the base is level with the ground).
func _shape_collision() -> void:
	for node in _body.get_children() + _hit.get_children():
		node.queue_free()
	if state == State.OPEN:
		return
	var solid := CollisionPolygon2D.new()
	var hit := CollisionPolygon2D.new()
	solid.polygon = _local(spec.outline(48))
	hit.polygon = _local(spec.outline(48, 6.0))
	_body.add_child(solid)
	_hit.add_child(hit)


func _local(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(point - spec.center)
	return result


# --- Every frame -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_gap = maxf(_gap - delta, 0.0)
	if state != State.HUMMING:
		return
	_hum -= delta
	if _hum <= 0.0:
		_collapse()


func _process(delta: float) -> void:
	if held:
		# The player in the tree is on another map: only the start counts.
		if is_baking():
			bake_on()
		return
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var distance := player.global_position.distance_to(global_position) if player != null else 0.0
	if _baked < 0 and distance < BAKE_NEAR:
		# A little each frame while one comes up to it; all at once if one is by it already.
		_bake(BAKE_BUDGET if distance > NEAR else -1)
	elif state == State.HUMMING and _baked == State.SEALED and _open_texture == null:
		_bake(BAKE_BUDGET, true)
	if distance > NEAR:
		return
	_time += delta
	for i in _run.size():
		if burnt[i] and _run[i] < 1.0:
			_run[i] = minf(_run[i] + delta / CRACK_TIME, 1.0)
	if state == State.HUMMING:
		_sprite.position = _origin + Vector2(1.0 if int(_time * 30.0) % 2 == 0 else -1.0, 0.0)
		if randf() < delta * 12.0 and embers != null:
			embers.burst(global_position + Vector2.from_angle(randf() * TAU) * spec.smallest() * 0.5, 1, 0.8)
	else:
		_sprite.position = _origin
	if state != State.OPEN:
		_puffs(delta)
	queue_redraw()


## Steam off a roof the ash melts on; now and then a spark out of a seam.
func _puffs(delta: float) -> void:
	if spec.thaw:
		_steam -= delta
		if _steam <= 0.0:
			_steam = randf_range(0.25, 0.5)
			var local := Vector2.from_angle(randf() * TAU) * spec.smallest() * randf_range(0.0, 0.7)
			NelvarPixelBurst.spawn(get_parent(), global_position + local - Vector2(0.0, _z(local)), STEAM, 2,
				Vector2(10.0, 30.0), 1.1, 20.0, -40.0)
	_spark -= delta
	if _spark <= 0.0:
		_spark = randf_range(0.8, 1.8)
		var open: Array[int] = []
		for i in burnt.size():
			if not burnt[i]:
				open.append(i)
		if not open.is_empty():
			var seam := spec.seams[open[randi() % open.size()]] + shift()
			NelvarPixelBurst.spawn(get_parent(), seam + Vector2.UP * 6.0, SPARK, 1, Vector2(40.0, 90.0), 0.5, 30.0, 200.0)


# --- Hits ---------------------------------------------------------------------------------

## A shot or a blow of the Wanderer rings off the crust with sparks.
func take_damage(_amount: float, from: Vector2 = Vector2.INF) -> void:
	if _gap > 0.0:
		return
	_gap = CLANG_GAP
	var at := global_position
	if from.is_finite() and from.distance_to(at) > 1.0:
		var angle := (from - at).angle()
		at += Vector2.from_angle(angle) * spec.radius_at(angle)
	if not is_inside_tree():
		return
	NelvarPixelBurst.spawn(get_parent(), at + Vector2.UP * 12.0, SPARK, 5, Vector2(50.0, 120.0), 0.4, 70.0, 260.0)
	NelvarOneShotSound.play(get_parent(), CLANG, at, -6.0, randf_range(1.15, 1.35), 0.0)


# --- Shape ---------------------------------------------------------------------------------

## The roof's height over a local point of its foot (-1 outside): a hump steep at its foot,
## each plate a little above or below the next, sunk along the borders. Leaves the plate there
## in _v_* (_paint() draws by it).
func _z(local: Vector2) -> float:
	var angle := local.angle()
	var u := local.length() / spec.radius_at(angle)
	if u >= 1.0:
		return -1.0
	var base := spec.height * (1.0 - pow(u, 2.4)) * (1.0 + 0.06 * sin(3.0 * angle + _phases.x) * u)
	_voronoi(local / STEP)
	var step := (_v_id - 0.5) * PLATE_STEP * minf(1.0, (1.0 - u) * 4.0)
	return maxf(base + step - (2.0 if _v_gap < 0.8 else 0.0), 0.0)


## The hump without its plates (for a plate's facet).
func _dome(local: Vector2) -> float:
	var u := minf(local.length() / spec.radius_at(local.angle()), 1.0)
	return spec.height * (1.0 - pow(u, 2.4))


## The image cell (column, row) a local point of the roof is drawn at; (-1, -1) off it.
func _cell_of(local: Vector2) -> Vector2:
	var z := _z(local)
	if z < 0.0:
		return Vector2(-1.0, -1.0)
	return ((local - Vector2(0.0, z) - _origin) / STEP).floor()


## The crack a burnt seam sends up the roof (local cells, in order).
func _run_line(rng: RandomNumberGenerator, seam: Vector2) -> PackedVector2Array:
	var cells := PackedVector2Array()
	var at := seam - seam.normalized() * STEP * 5.0
	var heading := (-seam).angle()
	var length := seam.length() * rng.randf_range(0.6, 0.85)
	var walked := 0.0
	while walked < length:
		var cell := _cell_of(at)
		if cell.x >= 0.0 and (cells.is_empty() or cells[cells.size() - 1] != cell):
			cells.append(cell)
		heading = lerp_angle(heading + rng.randf_range(-0.5, 0.5), (-at).angle(), 0.25)
		at += Vector2.from_angle(heading) * STEP * 0.6
		walked += STEP * 0.6
	return cells


## A seam's haze: the cells round its mouth (on the roof or the ground under it).
func _halo(i: int) -> PackedVector2Array:
	var cells := PackedVector2Array()
	var reach := 11
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var d := Vector2(x, y).length()
			if d > reach or d < 3.0:
				continue
			var local := _mouths[i] + Vector2(x, y) * STEP
			var cell := _cell_of(local)
			if cell.x < 0.0:
				cell = ((local - _origin) / STEP).floor()
			if not cells.has(cell):
				cells.append(cell)
	return cells


## The lava a seam drools onto the ground below its foot (cells).
func _drool(i: int) -> PackedVector2Array:
	var cells := PackedVector2Array()
	var out := _outs[i]
	var side := out.orthogonal()
	var foot := out * spec.radius_at(out.angle())
	for b in 7:
		var along := b * 0.5
		var half := 1.8 * (1.0 - along / 3.5) * (1.0 + 0.3 * sin(along * 2.1 + i))
		for a in range(-6, 7):
			var across := a * 0.5
			if absf(across) > half:
				continue
			var local := foot + out * (along - 0.5) * STEP + side * across * STEP
			if spec.radius_at(local.angle()) - local.length() > 0.0:
				continue
			var cell := ((local - _origin) / STEP).floor()
			if not cells.has(cell):
				cells.append(cell)
	return cells


# --- Art -----------------------------------------------------------------------------------

## The roof into an image, its surface drawn from north to south so nearer slopes cover the
## further ones; what glows (the borders, the seams' mouths) is kept where it is seen, drawn
## over it each frame. `open`: the flat base left once the roof is down. With a `budget`
## (microseconds) it goes on from where it stopped and stops when that is spent; the texture
## comes once it is all done. The base made before the roof falls is kept for the fall
## (_open_texture).
func _bake(budget: int = -1, open: bool = state == State.OPEN) -> void:
	var started := Time.get_ticks_usec()
	if _canvas == null:
		var size := Vector2i(roundi(-_origin.x * 2.0 / STEP) + 1, roundi((-_origin.y + spec.largest() + 8.0) / STEP) + 1)
		_canvas = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		_step = Bake.FLOOR if open else Bake.SURFACE
		_column = 0
		_glow = {}
		_seen_mouths = [{}, {}, {}]
	while true:
		if budget >= 0 and Time.get_ticks_usec() - started > budget:
			return
		if _step == Bake.FLOOR:
			_bake_floor(_column)
			_column += 1
			if _column >= _canvas.get_height():
				_bake_rubble()
				_column = _canvas.get_width()
				_step = Bake.SURFACE
		elif _step == Bake.SURFACE:
			if _column < _canvas.get_width():
				_bake_column(_column)
				_column += 1
			else:
				_bake_foot(_canvas)
				_bytes = _canvas.get_data()
				_edge = PackedInt32Array()
				_step = Bake.OUTLINE
				_column = 0
		else:
			_outline_row(_column)
			_column += 1
			if _column >= _canvas.get_height():
				break
	var dark := PackedByteArray([OUTLINE.r8, OUTLINE.g8, OUTLINE.b8, 255])
	for i in _edge:
		for k in 4:
			_bytes[i + k] = dark[k]
	_canvas.set_data(_canvas.get_width(), _canvas.get_height(), false, Image.FORMAT_RGBA8, _bytes)
	if not open:
		_cracks.clear()
		_crack_phase.clear()
		for at: Vector2i in _glow:
			_cracks.append(Vector2(at))
			_crack_phase.append(_hash(at.x * 3 + 1, at.y * 7 + 2) * TAU)
		for i in _slits.size():
			_slits[i] = PackedVector2Array()
			for at: Vector2i in _seen_mouths[i]:
				_slits[i].append(Vector2(at))
	var texture := ImageTexture.create_from_image(_canvas)
	_canvas = null
	_bytes = PackedByteArray()
	_edge = PackedInt32Array()
	_glow = {}
	_seen_mouths = []
	if open and state != State.OPEN:
		_open_texture = texture
		return
	_sprite.texture = texture
	_baked = state


## One column of the roof into the image, from north to south.
func _bake_column(column: int) -> void:
	var height := _canvas.get_height()
	var x := _origin.x + (column + 0.5) * STEP
	var y := -spec.largest() - 2.0
	while y < spec.largest() + 2.0:
		var local := Vector2(x, y)
		y += STEP * 0.5
		var z := _z(local)
		if z < 0.0:
			continue
		var row := floori((local.y - z - _origin.y) / STEP)
		if row < 0 or row >= height:
			continue
		var at := Vector2i(column, row)
		_canvas.set_pixelv(at, _paint(local, column, row))
		_glow.erase(at)
		for mouth in _seen_mouths:
			mouth.erase(at)
		if _kind == 1:
			_glow[at] = true
		elif _kind >= 2:
			_seen_mouths[_kind - 2][at] = true


## The colour of a point of the roof, by the plate _z() left in _v_*: a seam's mouth (_kind
## 2 + i: drawn each frame), a border (dark, or _kind 1: glowing), the plate's facet in the
## light, ash on it in a drift (or melting).
func _paint(local: Vector2, column: int, row: int) -> Color:
	_kind = 0
	var mouth := _mouth(local)
	if mouth >= 0:
		var part := mouth % 4
		if part == 0:
			_kind = 2 + mouth / 4
			return CRACK_DARK
		if part == 3:
			return CRUST[0]
		return LIP_LIT if part == 1 else LIP_DARK
	var u := local.length() / spec.radius_at(local.angle())
	var id := _v_id
	var facet := _facet(id, _v_site * STEP)
	var lit := clampf(facet.dot(LIGHT.normalized()), 0.0, 1.0)
	var drift := _drift(local, u)
	if _v_gap < 0.8:
		if u < 0.78 and _edge_glows():
			_kind = 1
			return CRACK_DARK
		if drift > 0.8 and not spec.thaw:
			return ASH[0]
		return CRUST[0]
	var crust := _ramp(CRUST, 0.2 + lit * 0.8 + (id - 0.5) * 0.15 - (0.2 if u > 0.93 else 0.0), column, row)
	if facet.z < 0.75 or drift <= 0.0:
		return crust
	var edge := 0.6 + _noise(local / STEP / 3.5) * 2.0
	return _ash(minf(_v_gap - edge, drift), lit, crust, column, row)


## Which part of a seam's mouth a point is: seam * 4 + 0 the glowing split, 1 its swollen lip
## in the light, 2 in shade, 3 the dark rim between; -1 off every mouth.
func _mouth(local: Vector2) -> int:
	var sun := Vector2(LIGHT.x, LIGHT.y).normalized()
	for i in _mouths.size():
		var q := local - _mouths[i]
		if q.length_squared() > 196.0 * STEP * STEP:
			continue
		var out := _outs[i]
		var a := q.dot(out.orthogonal()) / STEP
		var b := q.dot(out) / STEP
		var w := MOUTH.y * sqrt(maxf(0.0, 1.0 - (a / MOUTH.x) ** 2)) * (1.0 + 0.25 * sin(a * 1.3 + i * 1.7))
		if absf(a) < MOUTH.x and absf(b) < w:
			return i * 4
		if absf(a) < MOUTH.x + 0.9 and absf(b) < w + 0.9:
			return i * 4 + 3
		if absf(a) < MOUTH.x + 2.2 and absf(b) < w + 2.4:
			return i * 4 + (1 if q.dot(sun) > 0.0 else 2)
	return -1


## The plates at `p` (art pixels), PLATE across: sets _v_* (the hash inline: this runs for
## every point of the roof).
func _voronoi(p: Vector2) -> void:
	var q := p / PLATE
	var bx := floori(q.x)
	var by := floori(q.y)
	var d1 := 99.0
	var d2 := 99.0
	var s1 := Vector2.ZERO
	var s2 := Vector2.ZERO
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var ix := bx + ox + _salt
			var iy := by + oy
			var h := (ix * 73856093) ^ (iy * 19349663)
			h = (h ^ (h >> 13)) * 1274126177
			var hx := float((h ^ (h >> 16)) & 0xffff) / 65535.0
			h = ((iy + 911) * 73856093) ^ ((ix - 377) * 19349663)
			h = (h ^ (h >> 13)) * 1274126177
			var hy := float((h ^ (h >> 16)) & 0xffff) / 65535.0
			var site := Vector2(bx + ox + hx * 0.8 + 0.1, by + oy + hy * 0.8 + 0.1)
			var d := q.distance_squared_to(site)
			if d < d2:
				h = ((ix * 7 + 13) * 73856093) ^ ((iy * 5 - 3) * 19349663)
				h = (h ^ (h >> 13)) * 1274126177
				var id := float((h ^ (h >> 16)) & 0xffff) / 65535.0
				if d < d1:
					d2 = d1
					s2 = s1
					_v_id2 = _v_id
					d1 = d
					s1 = site
					_v_id = id
				else:
					d2 = d
					s2 = site
					_v_id2 = id
	_v_site = s1 * PLATE
	# The distance to the border between the two nearest, exact: a border is a pixel wide.
	_v_gap = absf((q - (s1 + s2) * 0.5).dot((s2 - s1).normalized())) * PLATE


## A plate's facet: the hump's slope at its middle, tilted a little its own way.
func _facet(id: float, site: Vector2) -> Vector3:
	var facet: Variant = _facets.get(id)
	if facet != null:
		return facet
	var gx := (_dome(site + Vector2(3.0, 0.0)) - _dome(site - Vector2(3.0, 0.0))) / 6.0
	var gy := (_dome(site + Vector2(0.0, 3.0)) - _dome(site - Vector2(0.0, 3.0))) / 6.0
	var tilt := Vector2(id - 0.5, _hash(int(id * 9999.0), 5) - 0.5) * 0.5
	var made := Vector3(-gx + tilt.x, -gy + tilt.y, 1.0).normalized()
	_facets[id] = made
	return made


## The border between the last two plates glows (GLOWING of them).
func _edge_glows() -> bool:
	var lo := minf(_v_id, _v_id2)
	var hi := maxf(_v_id, _v_id2)
	return _hash(int(lo * 65535.0), int(hi * 65535.0) + 71) < GLOWING


## Where ash lies on an empty roof (> 0, deeper inside): one to three broad drifts, more on
## the top than down the sides.
func _drift(local: Vector2, u: float) -> float:
	return (_noise(local / STEP / 11.0 + Vector2(3.7, 1.3)) - 0.55 + (0.75 - u) * 0.35) * 6.0


## Ash on an empty one, ash melting to wet crust on the real one, or `crust` where none lies;
## `cover` > 0 where it would lie, deeper inside it.
func _ash(cover: float, lit: float, crust: Color, column: int, row: int) -> Color:
	if cover <= 0.0:
		return crust
	if spec.thaw:
		# Melting: dark wet crust that glistens, no grey left.
		if cover < 0.5:
			return crust
		return GLOSS if _hash(column * 3, row * 5) < 0.06 else (WET if lit < 0.45 else WET_LIT)
	if cover < 0.6:
		return ASH[0]
	return ASH[clampi(floori(1.0 + lit * 2.6), 1, 3)]


## Smooth noise (0..1) at `p` (art pixels).
func _noise(p: Vector2) -> float:
	var i := p.floor()
	var f := p - i
	f = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var x := int(i.x) + _salt
	var y := int(i.y)
	return lerpf(lerpf(_hash(x, y), _hash(x + 1, y), f.x), lerpf(_hash(x, y + 1), _hash(x + 1, y + 1), f.x), f.y)


## Picks from `colors` by `level` (0..1), dithered between two neighbours.
static func _ramp(colors: Array[Color], level: float, x: int, y: int) -> Color:
	var t := clampf(level, 0.0, 0.9999) * (colors.size() - 1)
	var i := int(t)
	if (t - i) * 16.0 > BAYER[(y & 3) * 4 + (x & 3)] + 0.5:
		i += 1
	return colors[mini(i, colors.size() - 1)]


## One row of the base left once the roof is down, flat on the ground: a rim of the roof's
## broken crust round it (light plates, a dark step down inside), a floor of sooty plates, an
## ember here and there still in a border.
func _bake_floor(row: int) -> void:
	for column in _canvas.get_width():
		var local := _origin + (Vector2(column, row) + Vector2(0.5, 0.5)) * STEP
		var r := local.length()
		var edge := spec.radius_at(local.angle())
		if r >= edge:
			continue
		_voronoi(local / STEP)
		var rim := edge - r < spec.wall
		var color: Color
		if _v_gap < 0.8:
			color = EMBER if not rim and r < edge * 0.8 and _edge_glows() else CRUST[0]
		elif rim:
			color = _ramp(CRUST, 0.48 + (_v_id - 0.5) * 0.25, column, row)
		elif edge - r < spec.wall + STEP:
			color = CRUST[1]
		else:
			color = _ramp(FLOOR, 0.35 + (_v_id - 0.5) * 0.3 + (_noise(local / STEP / 4.0) - 0.5) * 0.3, column, row)
		_canvas.set_pixel(column, row, color)


## Rubble of the roof over the floor, most of it by the rim.
func _bake_rubble() -> void:
	var image := _canvas
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed + 1
	for i in 70:
		var angle := rng.randf() * TAU
		var r := spec.radius_at(angle) - spec.wall - rng.randf_range(0.0, 34.0)
		if i < 18:
			r = spec.radius_at(angle) * rng.randf_range(0.15, 0.7)
		var cell := ((Vector2.from_angle(angle) * r - _origin) / STEP).floor()
		var big := rng.randf() < 0.4
		for dx in (3 if big else 2):
			for dy in 2:
				_put(image, cell + Vector2(dx, dy), CRUST[4 if dy == 0 and dx > 0 else (3 if dy == 0 else 1)])
		for dx in range(-1, (3 if big else 2) + 1):
			_put_empty(image, cell + Vector2(dx, -1), OUTLINE)
			_put_empty(image, cell + Vector2(dx, 2), OUTLINE)
		_put_empty(image, cell + Vector2(-1, 0), OUTLINE)
		_put_empty(image, cell + Vector2(-1, 1), OUTLINE)
		_put_empty(image, cell + Vector2(3 if big else 2, 0), OUTLINE)
		_put_empty(image, cell + Vector2(3 if big else 2, 1), OUTLINE)


## Where the foot touches the lava, a line of its glow.
func _bake_foot(image: Image) -> void:
	if crater == null:
		return
	for i in 160:
		var angle := TAU * i / 160.0
		var local := Vector2.from_angle(angle) * (spec.radius_at(angle) - 1.0)
		if crater.land_at(spec.center + local, spec.floe) > 10.0:
			continue
		var cell := ((local - _origin) / STEP).floor()
		_put(image, cell, LAVA_EDGE)


## One row of the dark line round the shape's edge: its empty pixels by a coloured one (not
## by the line) are kept to be darkened once every row is looked at (on the image's bytes).
func _outline_row(y: int) -> void:
	var width := _canvas.get_width()
	var height := _canvas.get_height()
	var dark := Vector3i(OUTLINE.r8, OUTLINE.g8, OUTLINE.b8)
	for x in width:
		var i := (y * width + x) * 4
		if _bytes[i + 3] > 0:
			continue
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var n := (ny * width + nx) * 4
			if _bytes[n + 3] > 0 and not (_bytes[n] == dark.x and _bytes[n + 1] == dark.y and _bytes[n + 2] == dark.z):
				_edge.append(i)
				break


func _put(image: Image, cell: Vector2, color: Color) -> void:
	var at := Vector2i(cell)
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height():
		image.set_pixelv(at, color)


func _put_empty(image: Image, cell: Vector2, color: Color) -> void:
	var at := Vector2i(cell)
	if at.x >= 0 and at.y >= 0 and at.x < image.get_width() and at.y < image.get_height() \
			and image.get_pixelv(at).a == 0.0:
		image.set_pixelv(at, color)


static func _hash(a: int, b: int) -> float:
	var h := (a * 73856093) ^ (b * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


## The light over the baked crust: each seam's haze and drool, the borders' glow (golden and
## flickering on the real one, a steady red on an empty one), the seams' red-hot mouths (black
## once burnt, an ember or two dying in them), the burnt seams' cracks running up.
func _draw() -> void:
	if _baked < 0 or state == State.OPEN:
		return
	var cell := Vector2(STEP, STEP)
	var shake := _sprite.position - _origin
	var hum := 1.0 if state == State.HUMMING else 0.0
	_draw_mouths(shake, hum)
	for i in _cracks.size():
		var color: Color
		if spec.gold:
			var flicker := 0.5 + 0.5 * sin(_time * 7.0 + _crack_phase[i]) * sin(_time * 2.3 + _crack_phase[i] * 1.7)
			color = GOLD[clampi(floori(flicker * 3.0 + hum), 0, 2)]
		else:
			color = RED_CORE if i % 3 == 0 or hum > 0.0 else RED
		draw_rect(Rect2(_origin + shake + _cracks[i] * STEP, cell), color)
	for i in _slits.size():
		for k in _slits[i].size():
			var c := _slits[i][k]
			var color := BURNT
			if not burnt[i]:
				var heat := 0.5 + 0.5 * sin(_time * 4.0 - c.y * 0.9 + c.x * 0.4 + i * 2.0)
				color = SEAM_HOT[clampi(floori(heat * 2.6 + hum), 0, 2)]
			elif _hash(int(c.x), int(c.y)) < 0.12:
				color = CRACK_DARK.lerp(RED, 0.35 + 0.25 * sin(_time * 2.0 + k))
			draw_rect(Rect2(_origin + shake + c * STEP, cell), color)
		if burnt[i]:
			var run := _runs[i]
			var shown := floori(run.size() * _run[i])
			for k in shown:
				var color := GOLD[1] if spec.gold else RED
				if k == shown - 1 and _run[i] < 1.0:
					color = SEAM_HOT[2]
				draw_rect(Rect2(_origin + shake + run[k] * STEP, cell), color)


## Each seam's warm haze (dithered, breathing) and the lava it drools at its foot; once burnt,
## the haze is gone and the drool a dark crust.
func _draw_mouths(shake: Vector2, hum: float) -> void:
	var cell := Vector2(STEP, STEP)
	for i in _halos.size():
		if not burnt[i]:
			var breath := 0.5 + 0.5 * sin(_time * 2.6 + i * 2.1)
			for c in _halos[i]:
				if (int(c.x) + int(c.y)) % 2 == 0:
					draw_rect(Rect2(_origin + shake + c * STEP, cell), Color(1.0, 0.45, 0.14, 0.18 + 0.14 * breath + 0.1 * hum))
		for k in _drools[i].size():
			var c := _drools[i][k]
			var color := DROOL_CRUST if burnt[i] else (LAVA_EDGE if k % 3 == 0 else RED_CORE)
			if not burnt[i] and sin(_time * 3.0 + c.y * 1.3 + c.x) > 0.6:
				color = SEAM_HOT[0]
			draw_rect(Rect2(_origin + c * STEP, cell), color)
