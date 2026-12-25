class_name NelvarSlideCrystals
extends Node2D
## Кристаллы Скольжения (Shift Застывшего, GDD §2.5.3): когда он докатился, вдоль пройденного
## пути и вокруг его конца из земли вырываются ледяные кристаллы. Всех в полосе пути
## (half_width по земле от отрезка «откуда — куда») они ранят и сразу замораживают — даже
## только что оттаявших; Единственного и мини-боссов держат на полном холоде. Пузыри Свистуна лопаются.
##
## Кристаллы только картинка: стоят STAND секунд, ничему не мешают, и осыпаются. Их облики
## (LOOKS) нарисованы один раз на всю игру (paint_looks(), при появлении Застывшего), иней
## под ними считает шейдер (slide_frost.gdshader): конец Скольжения не должен стоить кадра.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
## Через столько секунд после конца Скольжения кристаллы вырываются.
const DELAY := 0.06
const GROW := 0.08
const STAND := 0.45
const CRUMBLE := 0.25
## Шаг кристаллов вдоль пути, пиксели мира.
const STEP := 34.0
const SOUND := preload("res://assets/audio/sfx/frostbound_crystals.tres")
const LIGHT := Color8(214, 238, 255)
const MID := Color8(140, 192, 238)
const SHADE := Color8(70, 120, 196)
const DEEP := Color8(36, 66, 140)
const EDGE := Color8(14, 22, 52)
const GLINT := Color8(255, 255, 255)
const FROST := Color(0.85, 0.93, 1.0, 0.32)
const FROST_SHADER := preload("res://attacks/frostbound/slide_frost.gdshader")
## Облики кристаллов в ряд; каждый — LOOK текселей, точка на земле — в ORIGIN.
const LOOKS := 24
const LOOK := Vector2i(16, 17)
const ORIGIN := Vector2i(8, 16)

static var _looks: ImageTexture

var _frostbound: NelvarFrostbound
var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _half_width := 60.0
var _damage := 0.0
var _freeze := 2.0
var _age := 0.0
var _done := false
## Кристаллы: точка на земле (от узла), облик и задержка роста.
var _crystals: Array[Dictionary] = []
var _frost: ShaderMaterial


## Crystals along the slide from `from` to `to` (ground points) in `world`.
static func erupt(frostbound: NelvarFrostbound, world: Node, from: Vector2, to: Vector2, half_width: float,
		damage: float, freeze: float) -> NelvarSlideCrystals:
	var crystals := NelvarSlideCrystals.new()
	crystals._frostbound = frostbound
	crystals._from = from
	crystals._to = to
	crystals._half_width = half_width
	crystals._damage = damage
	crystals._freeze = freeze
	world.add_child(crystals)
	crystals.global_position = to
	crystals._place()
	return crystals


## Whether `point` (a ground point) is in the strip: no farther than half_width over the
## ground (depth counts double, as on every mark on the ground) from the slide's segment.
static func in_strip(point: Vector2, from: Vector2, to: Vector2, half_width: float) -> bool:
	var squash := Vector2(1.0, 2.0)
	var a := from * squash
	var b := to * squash
	var p := point * squash
	var nearest := Geometry2D.get_closest_point_to_segment(p, a, b)
	return p.distance_to(nearest) <= half_width


func _physics_process(delta: float) -> void:
	_age += delta
	if not _done and _age >= DELAY:
		_done = true
		_hit()
	_frost.set_shader_parameter(&"fade", _fade())
	(get_node(^"Frost") as Node2D).visible = _age >= DELAY
	queue_redraw()
	if _age >= DELAY + GROW + STAND + CRUMBLE:
		queue_free()


func _hit() -> void:
	var world := get_parent()
	if world != null:
		NelvarOneShotSound.play(world, SOUND, global_position, -4.0, randf_range(0.94, 1.06))
		var chips := NelvarFrostboundHits.chips_cloud(world)
		for crystal in _crystals:
			var at: Vector2 = global_position + crystal.at
			NelvarFrostboundHits.add_chips(chips, at + Vector2(0.0, -10.0), 4, Vector2(60.0, 180.0))
		chips.release()
	if not is_instance_valid(_frostbound):
		return
	var space := get_world_2d()
	var middle := (_from + _to) * 0.5
	var reach := _from.distance_to(_to) * 0.5 + _half_width * 2.0
	var mask := _frostbound.sight_mask
	for target in NelvarDevourerHits.in_circle(space, middle, reach):
		if not is_instance_valid(target) or not target is Node2D:
			continue
		var point := (target as Node2D).global_position
		if not in_strip(point, _from, _to, _half_width):
			continue
		var nearest := Geometry2D.get_closest_point_to_segment(point, _from, _to)
		if not NelvarDevourerHits.seen(space, nearest, target, mask):
			continue
		if not NelvarDevourerHits.is_enemy(target):
			target.call("take_damage", 1.0)
			continue
		if NelvarFrostboundHits.strike(_frostbound, target, _damage, 0.0):
			continue
		var cold := NelvarChill.of(target)
		if cold != null:
			cold.freeze(_freeze, true)


# Кристаллы — по обе стороны пути через STEP и кольцом вокруг его конца.
func _place() -> void:
	paint_looks()
	var random := RandomNumberGenerator.new()
	random.seed = hash(Vector2i(_to))
	var path := _to - _from
	var length := path.length()
	var along := path / length if length > 1.0 else Vector2.RIGHT
	var across := Vector2(-along.y, along.x)
	var spots: Array[Vector2] = []
	var steps := maxi(1, floori(length / STEP))
	for i in steps + 1:
		var base := _from + path * (float(i) / steps)
		for side: float in [-1.0, 1.0]:
			var offset := across * side * _half_width * random.randf_range(0.6, 0.85)
			spots.append(base + Vector2(offset.x, offset.y * 0.5) + along * random.randf_range(-6.0, 6.0))
	for k in 5:
		var angle := TAU * k / 5.0 + random.randf() * 0.6
		var offset := Vector2.from_angle(angle) * _half_width * random.randf_range(0.55, 0.8)
		spots.append(_to + Vector2(offset.x, offset.y * 0.5))
	for spot in spots:
		_crystals.append({"at": spot - global_position, "look": random.randi() % LOOKS,
			"delay": random.randf_range(0.0, 0.05)})
	_lay_frost(random.randi() & 0xFFFF)


# Иней на земле под полосой: прямоугольник вокруг неё, тексели — в шейдере.
func _lay_frost(pattern: int) -> void:
	var from := _from - global_position
	var to := _to - global_position
	var width := _half_width * 0.9
	_frost = ShaderMaterial.new()
	_frost.shader = FROST_SHADER
	_frost.set_shader_parameter(&"texel", TEXEL)
	_frost.set_shader_parameter(&"from", from)
	_frost.set_shader_parameter(&"to", to)
	_frost.set_shader_parameter(&"half_width", width)
	_frost.set_shader_parameter(&"pattern", pattern)
	_frost.set_shader_parameter(&"frost", FROST)
	var margin := Vector2(width, width * 0.5) + Vector2.ONE * TEXEL
	var area := Rect2(from, Vector2.ZERO).expand(to).grow_individual(margin.x, margin.y, margin.x, margin.y)
	var ground := Node2D.new()
	ground.name = "Frost"
	ground.show_behind_parent = true
	ground.material = _frost
	ground.draw.connect(func() -> void: ground.draw_rect(area, Color.WHITE))
	ground.hide()
	add_child(ground)


## Paints the crystals' looks, once a game: called ahead, or the first slide would.
static func paint_looks() -> void:
	if _looks != null:
		return
	var random := RandomNumberGenerator.new()
	random.seed = 20261225
	var image := Image.create(LOOK.x * LOOKS, LOOK.y, false, Image.FORMAT_RGBA8)
	for look in LOOKS:
		var cells := _crystal_cells(random.randf_range(26.0, 44.0), random.randf_range(6.0, 10.0),
			random.randf_range(-8.0, 8.0))
		for cell: Vector2i in cells:
			# Ряд под землёй нужен только кромке.
			if cell.y <= 0:
				image.set_pixelv(cell + ORIGIN + Vector2i(look * LOOK.x, 0), cells[cell])
	_looks = ImageTexture.create_from_image(image)


# Силуэт кристалла — клетки многоугольника (тексели от точки на земле) с цветом: светлая
# грань слева от ребра, тёмная справа, кромка, блик.
static func _crystal_cells(height: float, half: float, lean: float) -> Dictionary:
	var outline := PackedVector2Array([
		Vector2(-half, 2.0), Vector2(-half * 1.05, -height * 0.45), Vector2(lean, -height),
		Vector2(half * 0.95, -height * 0.5), Vector2(half, 2.0)])
	var inside := {}
	var x0 := floori((-half * 1.2 + minf(lean, 0.0)) / TEXEL)
	var x1 := ceili((half * 1.2 + maxf(lean, 0.0)) / TEXEL)
	var y0 := floori(-height * 1.05 / TEXEL)
	for cy in range(y0, 2):
		for cx in range(x0, x1 + 1):
			if Geometry2D.is_point_in_polygon((Vector2(cx, cy) + Vector2.ONE * 0.5) * TEXEL, outline):
				inside[Vector2i(cx, cy)] = true
	var cells := {}
	for cell: Vector2i in inside:
		var at := (Vector2(cell) + Vector2.ONE * 0.5) * TEXEL
		# Ребро — от вершины к середине основания.
		var ridge_x := lean * clampf(-at.y / height, 0.0, 1.0)
		var color := MID if at.x < ridge_x else SHADE
		if at.x < ridge_x and at.x > ridge_x - 5.0:
			color = LIGHT
		if at.y > -6.0:
			color = SHADE if at.x < ridge_x else DEEP
		var rim := not (inside.has(cell + Vector2i.LEFT) and inside.has(cell + Vector2i.RIGHT)
			and inside.has(cell + Vector2i.UP) and inside.has(cell + Vector2i.DOWN))
		cells[cell] = EDGE if rim else color
	var top := Vector2i(floori(lean * 0.6 / TEXEL) - 1, floori(-height * 0.7 / TEXEL))
	if cells.has(top) and cells[top] != EDGE:
		cells[top] = GLINT
	return cells


func _draw() -> void:
	var t := _age - DELAY
	if t < 0.0:
		return
	var fade := _fade()
	# Растёт из земли (вытягивается вверх), осыпаясь — оседает в неё.
	var sink := roundi((1.0 - fade) * 5.0)
	for crystal in _crystals:
		var grow := clampf((t - float(crystal.delay)) / GROW, 0.0, 1.0)
		if grow <= 0.0:
			continue
		var base: Vector2 = (crystal.at / TEXEL).floor() * TEXEL
		var rows := LOOK.y - sink
		var height := maxi(roundi(rows * grow), 1)
		draw_texture_rect_region(_looks,
			Rect2(base + Vector2(-ORIGIN.x, 1 - height) * TEXEL, Vector2(LOOK.x, height) * TEXEL),
			Rect2(int(crystal.look) * LOOK.x, 0, LOOK.x, rows), Color(1.0, 1.0, 1.0, fade))


## 1 while the crystals stand, down to 0 as they crumble.
func _fade() -> float:
	return 1.0 - clampf((_age - DELAY - GROW - STAND) / CRUMBLE, 0.0, 1.0)
