class_name NelvarLavaBubble
extends Node2D
## A lava bubble of the volcano (NelvarCraterData.Bubble, GDD §3.9): a hump of cooled crust on
## the rim's shore or at a broad floe's edge right by the lava, hollow under its roof. On a floe
## the map moves it with the floe (its spec's points are where they are while the floe rests:
## shift() is how far it has gone). One of the map's bubbles hides
## Тайник, the rest are empty; they look alike but for three signs: ash lies grey on an empty
## one and melts on the real one (thin steam rises off it); the light in its cracks is a
## steady red on an empty one and golden, flickering, on the real one; ember grass comes up
## at the real one's foot (the generator plants it: NelvarCraterCacheStage._sprouts()). Each
## empty one lacks one or two of them.
##
## It is solid for every way of moving (a body on the World layer: the walk, the throw, the
## flight and the dash), and nothing the Wanderer does breaks it: a shot or a blow rings off it
## with sparks (an area on the Enemies layer over it, as the player's shots and waves are
## areas and miss static bodies). Only the Fire Shark's fire opens it, through its three
## seams — swollen crust with a red-hot slit at its foot:
## - the shore seam by the lava: a shark's lunge passing over it (ram_point()) slams into the
##   crust there instead of biting (NelvarShark), and the seam burns through;
## - the two far seams: a shark's clot falling on one (catch_magma(), NelvarMagmaSpit) burns
##   it through, and no lava is left there.
## A burnt seam goes black and a crack runs from it up the roof. All three burnt, the bubble
## hums HUM_TIME, then its roof falls in: a ring of wall is left with a breach where the last
## seam was, rubble round it, dust and sparks; one walks in. The real one shows what it hid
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
## burns it.
const SEAM_HIT := 30.0
const SEAM_CATCH := 36.0
## The roof hums this long once the last seam burns, then falls.
const HUM_TIME := 1.5
## The breach in the wall: half its width round the bubble (radians); the wall's height.
const BREACH := 0.26
const WALL_HEIGHT := 26.0
## A burnt seam's crack runs up the roof this long.
const CRACK_TIME := 0.7
## Drawn and animated only while the player is this near; its art made this near.
const NEAR := 1100.0
const BAKE_NEAR := 1500.0
## A blow rings off it no more often than this.
const CLANG_GAP := 0.15
## An empty one's fountain: blots of lava round it, their warning and blow.
const FOUNTAIN_BLOTS := 7
const FOUNTAIN_WARN := 0.45
const FOUNTAIN_DAMAGE := 12.0
const FOUNTAIN_GROUP := &"bubble_lava"
const OUTLINE := Color8(14, 8, 10)
const CRUST: Array[Color] = [Color8(22, 14, 15), Color8(36, 23, 22), Color8(54, 35, 31), Color8(78, 54, 45), Color8(104, 74, 60)]
const ASH: Array[Color] = [Color8(98, 92, 90), Color8(128, 121, 117), Color8(160, 152, 146)]
const FLOOR: Array[Color] = [Color8(30, 22, 22), Color8(42, 32, 30), Color8(56, 44, 40)]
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
## Where the wall is broken once the roof is down (radians round its middle).
var breach := 0.0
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
## Per seam: its glowing slit (local cells), the crack it sends up the roof once burnt, how far
## that crack has run (0..1).
var _slits: Array[PackedVector2Array] = []
var _runs: Array[PackedVector2Array] = []
var _run := PackedFloat32Array([0.0, 0.0, 0.0])
## The roof's cracks (local cells, the glow drawn over them) and a phase per cell.
var _cracks := PackedVector2Array()
var _crack_phase := PackedFloat32Array()


func setup(bubble: NelvarCraterData.Bubble, map_data: NelvarCraterData) -> void:
	spec = bubble
	crater = map_data
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed
	_phases = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	var reach := ceilf((spec.largest() + 8.0) / STEP) * STEP
	_origin = Vector2(-reach, -reach - ceilf((spec.height + 8.0) / STEP) * STEP)
	_slits.clear()
	_runs.clear()
	for i in spec.seams.size():
		_slits.append(_slit(spec.seams[i] - spec.center))
		_runs.append(_run_line(rng, spec.seams[i] - spec.center))
	_cracks.clear()
	_crack_phase.clear()
	var seen := {}
	for line in spec.cracks:
		for i in line.size() - 1:
			var a := line[i] - spec.center
			var b := line[i + 1] - spec.center
			for s in 3:
				var cell := _cell_of(a.lerp(b, s / 3.0))
				if cell.x >= 0.0 and not seen.has(cell):
					seen[cell] = true
					_cracks.append(cell)
					_crack_phase.append(rng.randf() * TAU)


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
	# The breach where the last seam burnt (a far one when the console opened it).
	var last := 1
	for i in burnt.size():
		if burnt[i]:
			last = i
	breach = (spec.seams[last] - spec.center).angle()
	_rumble.stop()
	_shape_collision()
	_baked = -1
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


## Its body and the area its hits land on: its outline while the roof stands, the ring of wall
## with its breach after.
func _shape_collision() -> void:
	for node in _body.get_children() + _hit.get_children():
		node.queue_free()
	var solid := CollisionPolygon2D.new()
	var hit := CollisionPolygon2D.new()
	if state == State.OPEN:
		solid.polygon = _ring(0.0)
		hit.polygon = _ring(6.0)
	else:
		solid.polygon = _local(spec.outline(48))
		hit.polygon = _local(spec.outline(48, 6.0))
	_body.add_child(solid)
	_hit.add_child(hit)


func _local(points: PackedVector2Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point in points:
		result.append(point - spec.center)
	return result


## The wall left round the breach (local), `grow` past it on both sides.
func _ring(grow: float) -> PackedVector2Array:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var steps := 44
	for i in steps + 1:
		var angle := breach + BREACH + (TAU - 2.0 * BREACH) * i / steps
		var out := Vector2.from_angle(angle)
		outer.append(out * (spec.radius_at(angle) + grow))
		inner.append(out * (spec.radius_at(angle) - spec.wall - grow))
	inner.reverse()
	return outer + inner


# --- Every frame -------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_gap = maxf(_gap - delta, 0.0)
	if state != State.HUMMING:
		return
	_hum -= delta
	if _hum <= 0.0:
		_collapse()


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	var distance := player.global_position.distance_to(global_position) if player != null else 0.0
	if _baked < 0 and distance < BAKE_NEAR:
		_bake()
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

## The roof's height over a local point of its foot (-1 outside).
func _z(local: Vector2) -> float:
	var angle := local.angle()
	var u := local.length() / spec.radius_at(angle)
	if u >= 1.0:
		return -1.0
	var bump := 1.0 + 0.08 * sin(3.0 * angle + _phases.x) * u + 0.05 * sin(5.0 * angle + 6.0 * u + _phases.y)
	return spec.height * (1.0 - u * u) * bump


## The wall's height over a local point (-1 off it: inside, outside, in the breach).
func _wall_z(local: Vector2) -> float:
	var angle := local.angle()
	var edge := spec.radius_at(angle)
	var r := local.length()
	if r >= edge or r < edge - spec.wall:
		return -1.0
	var off := absf(angle_difference(angle, breach))
	if off < BREACH:
		return -1.0
	var across := (edge - r) / spec.wall
	var jag := 0.72 + 0.2 * sin(9.0 * angle + _phases.z) + 0.1 * sin(23.0 * angle + _phases.x)
	var taper := clampf((off - BREACH) / 0.2, 0.25, 1.0)
	return WALL_HEIGHT * pow(sin(PI * across), 0.5) * jag * taper


## The image cell (column, row) a local point of the roof is drawn at; (-1, -1) off it.
func _cell_of(local: Vector2) -> Vector2:
	var z := _z(local)
	if z < 0.0:
		return Vector2(-1.0, -1.0)
	return ((local - Vector2(0.0, z) - _origin) / STEP).floor()


## The slit of a seam (local cells): up the slope from its foot, 2 pixels wide.
func _slit(seam: Vector2) -> PackedVector2Array:
	var cells := PackedVector2Array()
	var normal := seam.normalized()
	var side := normal.orthogonal()
	var foot := normal * spec.radius_at(seam.angle()) - normal * 2.0
	for k in 9:
		for w: float in [-0.5, 0.5]:
			var cell := _cell_of(foot - normal * (k * STEP * 0.7) + side * w * STEP)
			if cell.x >= 0.0 and not cells.has(cell):
				cells.append(cell)
	return cells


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


# --- Art -----------------------------------------------------------------------------------

## The crust (or, once the roof is down, the floor and the ring of wall) into an image: the
## roof's surface drawn from north to south, so nearer slopes cover the further ones.
func _bake() -> void:
	var size := Vector2i(roundi(-_origin.x * 2.0 / STEP) + 1, roundi((-_origin.y + spec.largest() + 8.0) / STEP) + 1)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var light := Vector3(0.55, -0.55, 0.65).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed + 1
	var open := state == State.OPEN
	var top := -spec.largest() - 2.0
	if open:
		_bake_floor(image, rng)
	for column in size.x:
		var x := _origin.x + (column + 0.5) * STEP
		var y := top
		while y < spec.largest() + 2.0:
			var local := Vector2(x, y)
			y += STEP * 0.5
			var z := _wall_z(local) if open else _z(local)
			if z < 0.0:
				continue
			var row := floori((local.y - z - _origin.y) / STEP)
			if row < 0 or row >= size.y:
				continue
			var dx := ((_wall_z(local + Vector2(2.0, 0.0)) if open else _z(local + Vector2(2.0, 0.0))) - z) * 0.5
			var dy := ((_wall_z(local + Vector2(0.0, 2.0)) if open else _z(local + Vector2(0.0, 2.0))) - z) * 0.5
			var normal := Vector3(-dx, -dy, 1.0).normalized()
			var lit := clampf(normal.dot(light), 0.0, 1.0)
			var u := local.length() / spec.radius_at(local.angle())
			var shade := lit * 4.2 + (_hash(column, row) - 0.5) * 0.9
			if u > 0.95:
				shade -= 1.0
			var color := CRUST[clampi(floori(shade), 0, CRUST.size() - 1)]
			# Ash lies on the empty ones' roofs (thickest where it is flat); the real one's melts.
			if not spec.thaw and not open and normal.z > 0.8 and _hash(row, column) < (normal.z - 0.8) * 4.5:
				color = ASH[clampi(floori(lit * 3.0 + _hash(column + 7, row) * 0.8), 0, ASH.size() - 1)]
			image.set_pixel(column, row, color)
	if not open:
		_bake_seams(image)
		for cell in _cracks:
			_put(image, cell, CRACK_DARK)
	_bake_foot(image)
	_outline(image)
	_sprite.texture = ImageTexture.create_from_image(image)
	_baked = state


## The floor under the fallen roof: dark ash, rubble along the wall and out of the breach.
func _bake_floor(image: Image, rng: RandomNumberGenerator) -> void:
	for row in image.get_height():
		for column in image.get_width():
			var local := _origin + (Vector2(column, row) + Vector2(0.5, 0.5)) * STEP
			var angle := local.angle()
			var edge := spec.radius_at(angle)
			var r := local.length()
			var in_breach := absf(angle_difference(angle, breach)) < BREACH and r < edge + 4.0
			if r < edge - spec.wall + 2.0 or in_breach:
				var k := 1
				var h := _hash(column, row)
				if h < 0.2:
					k = 0
				elif h > 0.88:
					k = 2
				image.set_pixel(column, row, FLOOR[k])
	# Rubble of the roof along the inside of the wall and spilled out of the breach.
	for i in 70:
		var angle := rng.randf() * TAU
		var r := spec.radius_at(angle) - spec.wall - rng.randf_range(0.0, 34.0)
		if i < 18:
			angle = breach + rng.randf_range(-BREACH, BREACH)
			r = spec.radius_at(angle) + rng.randf_range(-30.0, 28.0)
		var cell := ((Vector2.from_angle(angle) * r - _origin) / STEP).floor()
		var big := rng.randf() < 0.4
		for dx in (3 if big else 2):
			for dy in 2:
				_put(image, cell + Vector2(dx, dy), CRUST[3 if dy == 0 and dx > 0 else (2 if dy == 0 else 1)])
		for dx in range(-1, (3 if big else 2) + 1):
			_put_empty(image, cell + Vector2(dx, -1), OUTLINE)
			_put_empty(image, cell + Vector2(dx, 2), OUTLINE)
		_put_empty(image, cell + Vector2(-1, 0), OUTLINE)
		_put_empty(image, cell + Vector2(-1, 1), OUTLINE)
		_put_empty(image, cell + Vector2(3 if big else 2, 0), OUTLINE)
		_put_empty(image, cell + Vector2(3 if big else 2, 1), OUTLINE)


## Each seam: swollen crust round a slit with dark lips (the slit itself is drawn each frame).
func _bake_seams(image: Image) -> void:
	for i in spec.seams.size():
		var seam := spec.seams[i] - spec.center
		var normal := seam.normalized()
		var side := normal.orthogonal()
		var foot := normal * spec.radius_at(seam.angle()) - normal * 2.0
		for k in 10:
			var along := foot - normal * (k * STEP * 0.7)
			for w: float in [-2.5, 2.5, -3.5, 3.5]:
				var cell := _cell_of(along + side * w * STEP)
				if cell.x >= 0.0:
					_put(image, cell, CRUST[4] if absf(w) < 3.0 and w > 0.0 else CRUST[3])
			for w: float in [-1.5, 1.5]:
				var cell := _cell_of(along + side * w * STEP)
				if cell.x >= 0.0:
					_put(image, cell, CRACK_DARK)


## Where the foot touches the lava, a line of its glow.
func _bake_foot(image: Image) -> void:
	if crater == null:
		return
	for i in 160:
		var angle := TAU * i / 160.0
		var local := Vector2.from_angle(angle) * (spec.radius_at(angle) - 1.0)
		if crater.land_at(spec.center + local, spec.floe) > 10.0:
			continue
		if state == State.OPEN and absf(angle_difference(angle, breach)) < BREACH:
			continue
		var cell := ((local - _origin) / STEP).floor()
		_put(image, cell, LAVA_EDGE)


## A dark line round the shape's edge.
func _outline(image: Image) -> void:
	var size := image.get_size()
	var edge: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			if image.get_pixel(x, y).a > 0.0:
				continue
			for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var n := Vector2i(x, y) + d
				if n.x >= 0 and n.y >= 0 and n.x < size.x and n.y < size.y and image.get_pixelv(n).a > 0.0 \
						and image.get_pixelv(n) != OUTLINE:
					edge.append(Vector2i(x, y))
					break
	for cell in edge:
		image.set_pixelv(cell, OUTLINE)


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


## The light over the baked crust: the cracks' glow (golden and flickering on the real one,
## a steady red on an empty one), the seams' red-hot slits, the burnt seams' cracks running up.
func _draw() -> void:
	if _baked < 0 or state == State.OPEN:
		return
	var cell := Vector2(STEP, STEP)
	var shake := _sprite.position - _origin
	var hum := 1.0 if state == State.HUMMING else 0.0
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
			var color := BURNT
			if not burnt[i]:
				var heat := 0.5 + 0.5 * sin(_time * 5.0 + k * 0.9 + i * 2.0)
				color = SEAM_HOT[clampi(floori(heat * 2.6), 0, 2)]
			draw_rect(Rect2(_origin + shake + _slits[i][k] * STEP, cell), color)
		if burnt[i]:
			var run := _runs[i]
			var shown := floori(run.size() * _run[i])
			for k in shown:
				var color := GOLD[1] if spec.gold else RED
				if k == shown - 1 and _run[i] < 1.0:
					color = SEAM_HOT[2]
				draw_rect(Rect2(_origin + shake + run[k] * STEP, cell), color)
