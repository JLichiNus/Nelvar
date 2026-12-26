class_name NelvarSkaterRing
extends Node2D
## The ring Skaters cut in the ice round the player (NelvarSkater): a groove drawn from where
## each cutter began, one way round. Closed, the ice inside cracks for `crack_time` and
## spikes burst out of it, hurting a player on the ground inside, once. The groove itself is
## harmless and may be crossed. A cutter knocked off it, held or killed breaks it up: what
## was cut fades and nothing comes.
##
## One Skater cuts it all; on a late map a second may join (join()), each then cutting only
## as far as the other's start. World positions (top_level), z -1 under everything that stands.
##
## The look is a few thousand texels, so none is drawn twice: the groove is laid in pieces, each
## drawn once it is cut, over it the cracks, drawn again as one more of their steps shows, and
## the spikes, one small picture per height. Fading only changes how opaque they are.

enum Phase { CUT, CRACK, SPIKES, FADE }

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const GROUP := &"skater_rings"
const MAX_CUTTERS := 2
## A second cutter starts at least this far (radians) from what is cut and from the first's start.
const JOIN_GAP := 0.5
const SPIKES_TIME := 0.45
const SPIKES_RISE := 0.08
const FADE_TIME := 0.5
const SPIKE_COUNT := 26
## Texels a spike reaches to each side of its foot's.
const BLADE_HALF := 3
const CRACK_COUNT := 11
## Steps of the groove (a texel each) in one piece.
const PIECE_STEPS := 48


## A stretch of the groove: `count` steps from the ring's step `first` of a cutter's part.
class Piece:
	extends Node2D
	var ring: NelvarSkaterRing
	var start := 0.0
	var first := 0
	var count := 0

	func _draw() -> void:
		ring._draw_groove(self)


var center := Vector2.ZERO
var radius := 120.0
## 1: the angles grow as it is cut, -1: they shrink.
var way := 1.0
var damage := 14.0
var crack_time := 0.6
var crack_stream: AudioStream
var spikes_stream: AudioStream
var groove_light := Color("f4feff")
var groove_color := Color("6fd2ea")
var groove_dark := Color("0d2c4c")

var _phase := Phase.CUT
var _phase_time := 0.0
var _base := 0.0
## Each cutter: {who, start (radians along `way` from _base), cut (radians), pieces (Array[Piece])}.
var _cutters: Array[Dictionary] = []
## Cracks (polylines) and spikes ([foot, height]) inside, from the centre.
var _cracks: Array[PackedVector2Array] = []
var _spikes: Array[Array] = []
## The look over the glow (_draw()), bottom up.
var _groove := Node2D.new()
var _crack_lines := Node2D.new()
var _blades := Node2D.new()
## Steps of the cracks shown now.
var _cracks_shown := 0
## A spike of each height (rows of texels), painted when first drawn.
static var _blade_art := {}


func _init() -> void:
	for layer: Node2D in [_groove, _crack_lines, _blades]:
		add_child(layer)
	_crack_lines.draw.connect(_draw_cracks)
	_blades.draw.connect(_draw_blades)


func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	z_index = -1
	add_to_group(GROUP)


## Begins at `angle` with its first cutter (index 0).
func begin(who: NelvarSkater, at: Vector2, reach: float, angle: float, turn: float) -> void:
	center = at
	radius = reach
	way = turn
	_base = angle
	_cutters = [{"who": who, "start": 0.0, "cut": 0.0, "pieces": []}]
	_lay_groove(_cutters[0])


## A second cutter at `angle`: its index, or -1 when it is full, already cut there or too
## near the first's start.
func join(who: NelvarSkater, angle: float) -> int:
	if not has_room():
		return -1
	var start := fposmod((angle - _base) * way, TAU)
	if start < float(_cutters[0]["cut"]) + JOIN_GAP or start > TAU - JOIN_GAP:
		return -1
	_cutters.append({"who": who, "start": start, "cut": 0.0, "pieces": []})
	_lay_groove(_cutters[-1])
	return _cutters.size() - 1


func has_room() -> bool:
	return is_cutting() and _cutters.size() < MAX_CUTTERS


func is_cutting() -> bool:
	return _phase == Phase.CUT


## Being cut or cracking: the next ring waits for this one.
func is_live() -> bool:
	return _phase == Phase.CUT or _phase == Phase.CRACK


func phase() -> Phase:
	return _phase


## Cutter `index` goes `angle` radians on; true once it has cut its part. The last one to
## do so closes the ring.
func advance(index: int, angle: float) -> bool:
	if not is_cutting():
		return true
	var cutter := _cutters[index]
	cutter["cut"] = minf(float(cutter["cut"]) + angle, _span(index))
	_lay_groove(cutter)
	if float(cutter["cut"]) < _span(index):
		return false
	for i in _cutters.size():
		if float(_cutters[i]["cut"]) < _span(i):
			return true
	_close()
	return true


## Where cutter `index` stands on the ring now.
func point_of(index: int) -> Vector2:
	var cutter := _cutters[index]
	return point_at(_base + (float(cutter["start"]) + float(cutter["cut"])) * way)


func point_at(angle: float) -> Vector2:
	return center + Vector2.from_angle(angle) * radius


## The ring is left unfinished: it fades and nothing comes. Not once it has closed.
func break_up() -> void:
	if is_cutting():
		_enter(Phase.FADE)


## How far cutter `index` has to cut: to the next one's start round the ring.
func _span(index: int) -> float:
	var own := float(_cutters[index]["start"])
	var span := TAU
	for i in _cutters.size():
		if i != index:
			span = minf(span, fposmod(float(_cutters[i]["start"]) - own, TAU))
	return span


func _enter(to: Phase) -> void:
	_phase = to
	_phase_time = 0.0
	_show_phase()


func _close() -> void:
	_plan_inside()
	NelvarOneShotSound.play(get_parent(), crack_stream, center, 0.0, 1.0, 0.0)
	_enter(Phase.CRACK)


## Cracks running in from the groove, spikes spread evenly over the inside (a sunflower's
## seeds, a little shaken).
func _plan_inside() -> void:
	for i in CRACK_COUNT:
		var angle := TAU * (i + randf_range(0.2, 0.8)) / CRACK_COUNT
		var line := PackedVector2Array()
		var reach := radius
		while reach > radius * randf_range(0.05, 0.3):
			line.append(Vector2.from_angle(angle) * reach)
			angle += randf_range(-0.22, 0.22)
			reach -= randf_range(12.0, 22.0)
		_cracks.append(line)
	for i in SPIKE_COUNT:
		var at := Vector2.from_angle(i * 2.39996 + randf_range(-0.2, 0.2)) \
			* radius * 0.93 * sqrt((i + 0.5) / SPIKE_COUNT)
		_spikes.append([at, randf_range(24.0, 42.0)])
	_spikes.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector2).y < (b[0] as Vector2).y)


func _physics_process(delta: float) -> void:
	_phase_time += delta
	match _phase:
		Phase.CUT:
			for i in _cutters.size():
				# A cutter that has done its part may die: its groove stays.
				var who: Variant = _cutters[i]["who"]
				if float(_cutters[i]["cut"]) < _span(i) and (not is_instance_valid(who) or (who as NelvarSkater).is_dead()):
					break_up()
					return
		Phase.CRACK:
			_show_phase()
			if _phase_time >= crack_time:
				_burst()
		Phase.SPIKES:
			if _phase_time <= SPIKES_RISE + delta:
				_show_phase()
			if _phase_time >= SPIKES_TIME:
				_enter(Phase.FADE)
		Phase.FADE:
			_show_phase()
			if _phase_time >= FADE_TIME:
				queue_free()


func _burst() -> void:
	_enter(Phase.SPIKES)
	NelvarOneShotSound.play(get_parent(), spikes_stream, center, 0.0, 1.0, 0.0)
	NelvarPixelBurst.spawn(get_parent(), center, groove_light, 16, Vector2(70.0, 200.0), 0.5, 100.0, 420.0)
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if NelvarSkater.stands(player) and player.global_position.distance_to(center) <= radius:
		player.call("take_damage", damage, center)


# --- look -----------------------------------------------------------------------

## The phase's time has moved: what shows of it.
func _show_phase() -> void:
	if _phase == Phase.FADE:
		var fade := _fade()
		_groove.modulate.a = fade
		_crack_lines.modulate.a = fade
	if _cracks.is_empty():
		return
	queue_redraw()
	var shown := 0
	for line in _cracks:
		shown += _steps_shown(line)
	if shown != _cracks_shown:
		_cracks_shown = shown
		_crack_lines.queue_redraw()
	if _phase != Phase.CRACK:
		_blades.queue_redraw()


func _fade() -> float:
	return maxf(0.0, 1.0 - _phase_time / FADE_TIME) if _phase == Phase.FADE else 1.0


## How far the cracks have run, 0..1.
func _warning() -> float:
	return clampf(_phase_time / maxf(crack_time, 0.01), 0.0, 1.0) if _phase == Phase.CRACK else 1.0


func _steps_shown(line: PackedVector2Array) -> int:
	return maxi(0, ceili(line.size() * _warning()) - 1)


## The closed ring's glow.
func _draw() -> void:
	if _cracks.is_empty():
		return
	var warn := _warning()
	var glow := 0.1 + 0.2 * warn
	# The last blink before the spikes.
	if _phase == Phase.CRACK and warn > 0.75 and int(_phase_time * 24.0) % 2 == 0:
		glow = 0.5
	draw_circle(center, radius, Color(groove_color, glow * _fade()))


## The groove of `cutter` as far as it is cut: only its last piece grows.
func _lay_groove(cutter: Dictionary) -> void:
	var steps := floori(float(cutter["cut"]) * radius / TEXEL) + 1
	var pieces: Array = cutter["pieces"]
	var laid := (pieces.size() - 1) * PIECE_STEPS + (pieces[-1] as Piece).count if not pieces.is_empty() else 0
	while laid < steps:
		if laid == pieces.size() * PIECE_STEPS:
			var next := Piece.new()
			next.ring = self
			next.start = float(cutter["start"])
			next.first = laid
			_groove.add_child(next)
			pieces.append(next)
		var piece: Piece = pieces[-1]
		piece.count = mini(steps - piece.first, PIECE_STEPS)
		piece.queue_redraw()
		laid = piece.first + piece.count


## A light cut with a dark twin under it and a blue rim outside.
func _draw_groove(piece: Piece) -> void:
	var step := TEXEL / radius
	for i in range(piece.first, piece.first + piece.count):
		var out := Vector2.from_angle(_base + (piece.start + i * step) * way)
		_cell(piece, center + out * (radius + TEXEL), Color(groove_color, 0.8))
		_cell(piece, center + out * (radius - TEXEL), Color(groove_dark, 0.75))
		_cell(piece, center + out * radius, groove_light)


func _draw_cracks() -> void:
	var color := Color(groove_light, 0.9)
	for line in _cracks:
		for i in _steps_shown(line):
			var from := center + line[i]
			var to := center + line[i + 1]
			var cells := maxi(1, ceili(from.distance_to(to) / TEXEL))
			for k in cells:
				_cell(_crack_lines, from.lerp(to, float(k) / cells), color)


func _draw_blades() -> void:
	if _phase != Phase.SPIKES and _phase != Phase.FADE:
		return
	var up := clampf(_phase_time / SPIKES_RISE, 0.0, 1.0) if _phase == Phase.SPIKES else _fade()
	for spike in _spikes:
		var rows := floori(float(spike[1]) * up / TEXEL)
		if rows <= 0:
			continue
		var art := _blade(rows)
		var foot := ((center + (spike[0] as Vector2)) / TEXEL).floor()
		_blades.draw_texture_rect(art, Rect2((foot - Vector2(BLADE_HALF, rows - 1)) * TEXEL,
			art.get_size() * TEXEL), false)


## A blade of ice `rows` high on its foot, its left side lit.
func _blade(rows: int) -> ImageTexture:
	var key := [rows, groove_dark, groove_light, groove_color]
	if not _blade_art.has(key):
		var image := Image.create(BLADE_HALF * 2 + 1, rows, false, Image.FORMAT_RGBA8)
		for row in rows:
			var half := floori((1.0 - float(row) / rows) * 2.5)
			for x in range(-half - 1, half + 2):
				image.set_pixel(x + BLADE_HALF, rows - 1 - row,
					groove_dark if absi(x) == half + 1 else groove_light if x < 0 or half == 0 else groove_color)
		_blade_art[key] = ImageTexture.create_from_image(image)
	return _blade_art[key]


func _cell(on: Node2D, at: Vector2, color: Color) -> void:
	on.draw_rect(Rect2((at / TEXEL).floor() * TEXEL, Vector2(TEXEL, TEXEL)), color)
