class_name NelvarFault
extends Node2D
## Трещина Разлома (GDD §2.4.2): светящаяся линия на земле, которую оставил удар Ваятеля
## (Молот — дугу, Гряда — линию, Частокол — кольцо). Держится LIFETIME, последние FADE
## секунд мигает и гаснет. Её взрывает способность, задевшая её (NelvarSculptorAbilities.
## detonate()): трещина вспыхивает и исчезает, а по ней бегут шипы, волна или корни.
##
## Похожа на настоящую трещину в земле: ломаный зигзаг (_build(): шаги разной длины, излом
## то в одну, то в другую сторону, изредка резкий), ширина гуляет от одного текселя до трёх
## и сходит на нет к концам; от неё отходят тонкие ответвления, иногда с веточкой. Сама
## щель тёмная; в глубоких (широких) местах в ней светится воля Ваятеля, кое-где ярко; нижний
## край щели подсвечен, как скол земли под светом сверху.
##
## Рисуется в _draw() на сетке текселей, как весь пиксель-арт: по клеткам — пока раскрывается
## (от начала к концу) и при взрыве, а раскрытая лежит одной картинкой (_picture): тысячи
## прямоугольников в каждом кадре дороги. Угасание — modulate.
##
## Раскладка по клеткам — самое дорогое в трещине; большую (кольцо Частокола) делают заранее,
## понемногу за кадр: prepare(), work() и, когда пора, place().
##
## points — изломы главной щели в мире, не дальше STEP_MAX друг от друга: по ним
## проверяется, задела ли её способность и пересекается ли она с другой трещиной.
## Ответвления — только рисунок.

const TEXEL := NelvarPixelArt.FIGURE_TEXEL
const LIFETIME := 6.0
const FADE := 1.0
## Изломы щели: шаг между ними и насколько они уходят вбок (мировые единицы).
const STEP_MIN := 9.0
const STEP_MAX := 16.0
const ZIG := 8.0
## Ширина щели в текселях.
const WIDTH_MIN := 1.0
const WIDTH_MAX := 3.6
## Посередине щель не уже этого.
const WIDTH_MIDDLE := 1.8
## Ответвление через столько единиц щели (от и до) и какой длины.
const BRANCH_GAP := Vector2(30.0, 65.0)
const BRANCH_LENGTH := Vector2(14.0, 34.0)
## Трещина раскрывается за OPEN_TIME; взорванная вспыхивает на BURST_TIME.
const OPEN_TIME := 0.2
const BURST_TIME := 0.22
## Трещины ближе этого считаются пересекающимися.
const MEET := 18.0
const DARK := Color8(30, 21, 18)
const DEEP := Color8(52, 74, 30)
const GLOW := Color8(170, 222, 92)
const CORE := Color8(236, 255, 170)
const LIP := Color(1.0, 0.94, 0.78, 0.28)
## Поперёк щели в один, два и три текселя.
const BAND_ONE: Array[int] = [0]
const BAND_TWO: Array[int] = [0, 1]
const BAND_THREE: Array[int] = [-1, 0, 1]
## Столько клеток раскладывается по видам за одну порцию работы.
const SORT_CELLS := 64
## Виды клеток рисунка, по возрастанию: подсвеченный край, щель, отсвет, свет, яркий свет.
enum Cell { LIP, DARK, DEEP, GLOW, CORE }
## Их цвета, и они же во вспышке взрыва.
const COLORS: Array[Color] = [LIP, DARK, DEEP, GLOW, CORE]
const BURST_COLORS: Array[Color] = [LIP, GLOW, CORE, CORE, CORE]

## Точки трещины в мире.
var points := PackedVector2Array()
## Кольцо: последняя точка соединена с первой.
var closed := false
## Кто её положил (&"hammer", &"spikes", &"palisade"): Молот не взрывает трещины Молота.
var source := &""
var age := 0.0

## Ширина щели в каждом изломе (тексели).
var _widths := PackedFloat32Array()
## Ответвления: [путь в мире, доля длины щели, где оно отходит].
var _branches: Array = []
## Путь, по которому она заказана (prepare()).
var path := PackedVector2Array()
## Точка сетки текселей в мире, где стоит узел.
var _origin := Vector2.ZERO
## Ещё не разложенная работа: отрезки щели и ответвлений (доводы _stroke() после клеток) и
## сколько их пройдено; разложенные клетки: клетка → [доля, вид]; клетки по видам.
var _strokes: Array = []
var _stroked := 0
var _grid := {}
var _keys: Array = []
var _sorted := 0
var _kinds: Array[Array] = [[], [], [], [], []]
var _ready_to_draw := false
## Раскрытая трещина целиком и её левая верхняя клетка.
var _picture: Image
var _texture: ImageTexture
var _corner := Vector2i.ZERO
## Клетки рисунка: [клетка, доля длины щели, когда она открывается, вид Cell].
var _cells: Array = []
var _burst := -1.0
var _shown := -1.0


## A new crack along `along` (world points), not in the world yet: place() it at once, or
## work() on it frame by frame first; free() it if it never comes to that.
static func prepare(along: PackedVector2Array, is_closed: bool) -> NelvarFault:
	var fault := NelvarFault.new()
	fault.path = along
	fault.closed = is_closed
	fault._origin = (along[0] / TEXEL).floor() * TEXEL
	fault._build(along)
	fault._plan()
	return fault


## Works out the picture's cells for about `usec` microseconds; true once all is done.
func work(usec: int) -> bool:
	var until := Time.get_ticks_usec() + usec
	while not _ready_to_draw:
		_step()
		if Time.get_ticks_usec() >= until:
			break
	return _ready_to_draw


## Laid on the ground of `world`; what work() has not done yet is done now.
func place(world: Node) -> void:
	while not _ready_to_draw:
		_step()
	_texture = ImageTexture.create_from_image(_picture)
	_picture = null
	NelvarDevourerHits.lay_on_ground(world, self)
	global_position = _origin


## Still on the ground and not blown up: it can be touched.
func is_alive() -> bool:
	return _burst < 0.0 and age < LIFETIME and not is_queued_for_deletion()


## The index of the first point where `touch` (Callable(Vector2) -> bool) holds; -1 if none.
func touched_at(touch: Callable) -> int:
	for i in points.size():
		if touch.call(points[i]):
			return i
	return -1


## Where this crack meets `other`: the index of the meeting point on `other`, -1 if they
## do not meet.
func meets(other: NelvarFault) -> int:
	var mine := _bounds().grow(MEET)
	if not mine.intersects(other._bounds()):
		return -1
	for j in other.points.size():
		var point := other.points[j]
		if not mine.has_point(point):
			continue
		for own in points:
			if own.distance_squared_to(point) <= MEET * MEET:
				return j
	return -1


## The crack split at point `index` into the runs a blast takes from there: both ways to
## the ends, or round both halves of a ring.
func runs_from(index: int) -> Array[PackedVector2Array]:
	var runs: Array[PackedVector2Array] = []
	var count := points.size()
	if closed:
		var half := count / 2
		var one := PackedVector2Array()
		var two := PackedVector2Array()
		for k in half + 1:
			one.append(points[(index + k) % count])
			two.append(points[posmod(index - k, count)])
		runs.append(one)
		runs.append(two)
		return runs
	var ahead := points.slice(index)
	var back := points.slice(0, index + 1)
	back.reverse()
	for run in [ahead, back]:
		if run.size() >= 2:
			runs.append(run)
	if runs.is_empty():
		runs.append(PackedVector2Array([points[index], points[index]]))
	return runs


## Blown up: it flares and is gone.
func burst() -> void:
	if _burst >= 0.0:
		return
	_burst = 0.0
	modulate = Color.WHITE
	visible = true
	queue_redraw()


## Pushed out by a newer one: it fades at once.
func vanish() -> void:
	if _burst < 0.0 and age < LIFETIME - FADE:
		age = LIFETIME - FADE * 0.3


func _process(delta: float) -> void:
	age += delta
	if _burst >= 0.0:
		_burst += delta
		modulate.a = clampf(1.0 - _burst / BURST_TIME, 0.0, 1.0)
		if _burst >= BURST_TIME:
			queue_free()
		return
	if age >= LIFETIME:
		queue_free()
		return
	var shown := 1.0 if age >= OPEN_TIME else snappedf(age / OPEN_TIME, 0.05)
	if shown != _shown:
		_shown = shown
		queue_redraw()
	# Гаснущая мигает и тает.
	var left := LIFETIME - age
	if left < FADE:
		visible = int(age * 12.0) % 2 == 0 or left > FADE * 0.6
		modulate.a = clampf(left / FADE, 0.2, 1.0)


func _draw() -> void:
	var size := Vector2.ONE * TEXEL
	var shown := 1.0 if _burst >= 0.0 else maxf(_shown, 0.0)
	if shown >= 1.0 and _burst < 0.0:
		draw_texture_rect(_texture, Rect2(Vector2(_corner) * TEXEL, _texture.get_size() * TEXEL), false)
		return
	var colors := BURST_COLORS if _burst >= 0.0 else COLORS
	for entry: Array in _cells:
		if entry[1] <= shown:
			draw_rect(Rect2(Vector2(entry[0]) * TEXEL, size), colors[entry[2]])


# Изломы главной щели вдоль `line` и её ширина в каждом; ответвления. Концы открытой
# трещины стоят на месте и тоньше; кольцо ломается по кругу без шва.
func _build(line: PackedVector2Array) -> void:
	var base := _resample(line, closed)
	var dists: PackedFloat32Array = base[1]
	var along: PackedVector2Array = base[0]
	var total := dists[dists.size() - 1]
	var d := 0.0
	var shift := 0.0
	var width := randf_range(2.4, 3.2)
	while d < total - (STEP_MIN if closed else 0.5):
		var at := _sample(along, dists, d)
		var normal: Vector2 = at[1]
		# Излом: сдвиг вбок отчасти держится от прошлого, отчасти случаен; изредка резкий
		# скачок — так щель идёт неровными прямыми кусками, а не пилой.
		var jump := randf_range(-ZIG, ZIG) * (1.8 if randf() < 0.12 else 1.0)
		shift = clampf(shift * 0.55 + jump, -ZIG * 1.6, ZIG * 1.6)
		var taper := 1.0 if closed else clampf(minf(d, total - d) / 22.0, 0.0, 1.0)
		points.append((at[0] as Vector2) + normal * shift * taper)
		# Ширина гуляет вокруг средней: глубокие светящиеся куски чередуются с узкими тёмными.
		width = clampf(width + (2.2 - width) * 0.3 + randf_range(-1.0, 1.0), WIDTH_MIDDLE, WIDTH_MAX)
		_widths.append(lerpf(WIDTH_MIN, width, clampf(taper * 1.5, 0.0, 1.0)))
		d += randf_range(STEP_MIN, STEP_MAX)
	if not closed:
		points.append(line[line.size() - 1])
		_widths.append(WIDTH_MIN)
	# Ответвления: тонкие, ломаные, под углом к щели, иногда с веточкой.
	var next := randf_range(BRANCH_GAP.x * 0.5, BRANCH_GAP.y)
	var walked := 0.0
	for i in range(1, points.size() - 1):
		walked += points[i - 1].distance_to(points[i])
		if walked < next or (not closed and minf(walked, total - walked) < 18.0):
			continue
		next = walked + randf_range(BRANCH_GAP.x, BRANCH_GAP.y)
		var heading := (points[i + 1] - points[i - 1]).normalized()
		var turn := deg_to_rad(randf_range(30.0, 70.0)) * (1.0 if randf() < 0.5 else -1.0)
		var twig := _twig(points[i], heading.rotated(turn), randf_range(BRANCH_LENGTH.x, BRANCH_LENGTH.y))
		_branches.append([twig, walked / total])
		if randf() < 0.35 and twig.size() > 2:
			var fork := twig[twig.size() / 2]
			var fork_heading := heading.rotated(turn - signf(turn) * deg_to_rad(randf_range(40.0, 70.0)))
			_branches.append([_twig(fork, fork_heading, randf_range(7.0, 15.0)), walked / total + 0.03])


# Тонкий ломаный побег трещины из `from` в сторону `heading`, `length` в длину.
static func _twig(from: Vector2, heading: Vector2, length: float) -> PackedVector2Array:
	var twig := PackedVector2Array([from])
	var steps := maxi(roundi(length / 7.0), 2)
	var at := from
	for k in steps:
		heading = heading.rotated(randf_range(-0.6, 0.6))
		at += heading * length / steps
		twig.append(at)
	return twig


# Путь через каждые 2 единицы и пройденная длина до каждой точки.
static func _resample(line: PackedVector2Array, is_closed: bool) -> Array:
	var along := PackedVector2Array()
	var dists := PackedFloat32Array()
	var count := line.size()
	var segments := count if is_closed else count - 1
	var total := 0.0
	for i in segments:
		var a := line[i]
		var b := line[(i + 1) % count]
		var steps := maxi(ceili(a.distance_to(b) / 2.0), 1)
		for k in steps:
			along.append(a.lerp(b, float(k) / steps))
			dists.append(total + a.distance_to(b) * k / steps)
		total += a.distance_to(b)
	along.append(line[0] if is_closed else line[count - 1])
	dists.append(total)
	return [along, dists]


# Точка пути на длине `d` и нормаль к нему там.
static func _sample(along: PackedVector2Array, dists: PackedFloat32Array, d: float) -> Array:
	var i := clampi(dists.bsearch(d), 1, along.size() - 1)
	var span := maxf(dists[i] - dists[i - 1], 0.001)
	var point := along[i - 1].lerp(along[i], clampf((d - dists[i - 1]) / span, 0.0, 1.0))
	var normal := (along[i] - along[i - 1]).normalized().orthogonal()
	return [point, normal]


# Отрезки рисунка: щель с её шириной и светом в глубине, ответвления. Клетка открывается,
# когда до неё дошло раскрытие (доля длины щели).
func _plan() -> void:
	var count := points.size()
	var segments := count if closed else count - 1
	var total := 0.0
	for i in segments:
		total += points[i].distance_to(points[(i + 1) % count])
	var walked := 0.0
	for i in segments:
		var a := points[i]
		var b := points[(i + 1) % count]
		var w0 := _widths[i]
		var w1 := _widths[(i + 1) % count] if closed or i + 1 < count else WIDTH_MIN
		var length := a.distance_to(b)
		_strokes.append([(a - _origin) / TEXEL, (b - _origin) / TEXEL, w0, w1, walked / total,
			(walked + length) / total, true])
		walked += length
	for branch: Array in _branches:
		var twig: PackedVector2Array = branch[0]
		var start: float = branch[1]
		for k in range(1, twig.size()):
			var width := lerpf(1.6, 1.0, float(k) / (twig.size() - 1))
			_strokes.append([(twig[k - 1] - _origin) / TEXEL, (twig[k] - _origin) / TEXEL, width, width,
				start + 0.02 * k, start + 0.02 * (k + 1), false])


# Одна порция работы: отрезок, потом клетки по SORT_CELLS — каждая в свой вид, а под щелью,
# где земли не тронуло, подсвеченный край.
func _step() -> void:
	if _stroked < _strokes.size():
		var stroke: Array = _strokes[_stroked]
		_stroked += 1
		_stroke(_grid, stroke[0], stroke[1], stroke[2], stroke[3], stroke[4], stroke[5], stroke[6])
		if _stroked == _strokes.size():
			_keys = _grid.keys()
			_start_picture()
		return
	var end := mini(_sorted + SORT_CELLS, _keys.size())
	for i in range(_sorted, end):
		var cell: Vector2i = _keys[i]
		var entry: Array = _grid[cell]
		_kinds[entry[1]].append([cell, entry[0], entry[1]])
		_picture.set_pixelv(cell - _corner, COLORS[entry[1]])
		var below := cell + Vector2i.DOWN
		if (below.x * 5 + below.y * 3) % 4 != 0 and not _grid.has(below):
			_kinds[Cell.LIP].append([below, entry[0], Cell.LIP])
			_picture.set_pixelv(below - _corner, LIP)
	_sorted = end
	if _sorted < _keys.size():
		return
	# Край — первым, свет — последним.
	for kind in _kinds:
		_cells.append_array(kind)
	_ready_to_draw = true
	_strokes.clear()
	_grid.clear()
	_keys.clear()
	_kinds.clear()


# Пустая картинка под все отрезки: щель не шире трёх клеток, под ней ещё край.
func _start_picture() -> void:
	var area := Rect2(_strokes[0][0], Vector2.ZERO)
	for stroke: Array in _strokes:
		area = area.expand(stroke[0]).expand(stroke[1])
	area = area.grow(3.0)
	_corner = Vector2i(area.position.floor())
	var size := Vector2i(area.end.ceil()) - _corner
	_picture = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)


# Отрезок щели от `a` до `b` (тексели), шириной от `w0` до `w1`; `main` — главная щель:
# в её глубине свет.
static func _stroke(cells: Dictionary, a: Vector2, b: Vector2, w0: float, w1: float, open0: float,
		open1: float, main: bool) -> void:
	var steps := maxi(ceili(a.distance_to(b) * 2.0), 1)
	var normal := (b - a).normalized().orthogonal()
	for k in steps + 1:
		var t := float(k) / steps
		var center := a.lerp(b, t)
		var width := lerpf(w0, w1, t)
		var open := minf(lerpf(open0, open1, t), 1.0)
		# Поперёк щели: один тексель, два или три; свет — только в середине трёх, между
		# тёмными краями, иначе он читается линией, а не щелью.
		var band := BAND_ONE if width < 1.5 else (BAND_TWO if width < 2.5 else BAND_THREE)
		for j in band:
			var cell := Vector2i((center + normal * j).floor())
			var kind := Cell.DARK
			if main and band.size() == 3 and j == 0:
				kind = Cell.GLOW
				if width >= 3.0 and (cell.x * 7 + cell.y * 13) % 5 == 0:
					kind = Cell.CORE
			elif main and band.size() == 2 and j == 0 and width >= 2.2:
				kind = Cell.DEEP
			_put(cells, cell, open, kind)


static func _put(cells: Dictionary, cell: Vector2i, open: float, kind: int) -> void:
	if not cells.has(cell):
		cells[cell] = [open, kind]
		return
	var entry: Array = cells[cell]
	entry[0] = minf(entry[0], open)
	entry[1] = maxi(entry[1], kind)


func _bounds() -> Rect2:
	var rect := Rect2(points[0], Vector2.ZERO)
	for point in points:
		rect = rect.expand(point)
	return rect
