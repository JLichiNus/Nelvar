class_name NelvarHollowRoom
extends Node2D
## The room inside the trunk of the giant forest's Тайник (GDD §3.9): a piece of the scene far
## below the floor (NelvarThicketData.Cache.room), black all round. Its floor is the wood cut
## across, the year rings round its middle, soft with rot that glows here and there; its far
## wall the inside of the bark: fibres running up, streaks of resin, roots hanging from above,
## a few beetles crawling; in it the hole one came in by, bright with the day outside, its light
## falling on the floor. The oval of the floor is walled (World): the hole is the way out
## (the map: NelvarThicketMain).

const STEP := NelvarEarthData.PIXEL
const AXES := NelvarThicketData.Cache.ROOM_AXES
## How tall its far wall is drawn over the floor's north edge (world units).
const WALL := 150.0
## Black this far round it: no zoom shows past it.
const DARK := 3200.0
const WOOD: Array[Color] = [Color8(52, 34, 22), Color8(74, 50, 32), Color8(98, 68, 44), Color8(124, 90, 60)]
const RING := Color8(44, 28, 18)
const ROT: Array[Color] = [Color8(34, 70, 64), Color8(54, 120, 104), Color8(110, 196, 170)]
const BARK: Array[Color] = [Color8(24, 16, 12), Color8(40, 26, 18), Color8(58, 40, 28), Color8(80, 56, 38)]
const RESIN: Array[Color] = [Color8(150, 82, 18), Color8(214, 142, 36), Color8(248, 206, 104)]
const ROOT: Array[Color] = [Color8(30, 22, 16), Color8(56, 42, 30)]
const DAY: Array[Color] = [Color8(150, 176, 110), Color8(206, 226, 160), Color8(246, 250, 220)]
const BEETLE := Color8(22, 18, 20)
const BEETLE_SHINE := Color8(96, 120, 132)
const SHAFT := Color(0.95, 0.98, 0.8, 0.1)
const HOLE := Vector2(26.0, 34.0)

var _art: ImageTexture
var _art_rect: Rect2
## Beetles on the far wall: (x in art px, height up the wall 0..1, speed).
var _beetles: Array[Vector3] = []


## The room's picture and its beetles, for setup(); on any thread (it takes a third of a second).
static func paint(spec: NelvarThicketData.Cache) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = spec.appearance_seed + 11
	var image := _paint(rng)
	var beetles: Array[Vector3] = []
	for i in 4:
		beetles.append(Vector3(rng.randf_range(-0.8, 0.8) * AXES.x / STEP, rng.randf(), rng.randf_range(0.6, 1.4)))
	return [image, beetles]


## `painted`: what paint() gave.
func setup(spec: NelvarThicketData.Cache, painted: Array) -> void:
	name = "HollowRoom"
	position = spec.room
	z_index = -9
	var image: Image = painted[0]
	_art = ImageTexture.create_from_image(image)
	_art_rect = Rect2(Vector2(-image.get_width() * 0.5, -AXES.y / STEP - WALL / STEP - 2.0) * STEP,
		Vector2(image.get_size()) * STEP)
	_beetles = painted[1]
	_walls()


## The floor's oval, closed all round.
func _walls() -> void:
	var body := StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = NelvarObstacle.WORLD_LAYER
	body.collision_mask = 0
	var points := PackedVector2Array()
	for i in 65:
		points.append(Vector2.from_angle(TAU * i / 64.0) * AXES)
	var shape := CollisionPolygon2D.new()
	shape.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	shape.polygon = points
	body.add_child(shape)
	add_child(body)


func _process(delta: float) -> void:
	var moved := false
	for i in _beetles.size():
		var b := _beetles[i]
		var before := roundf(b.y * 30.0)
		b.y += delta * 0.012 * b.z
		if b.y > 1.0:
			b = Vector3(randf_range(-0.8, 0.8) * AXES.x / STEP, 0.0, b.z)
		_beetles[i] = b
		if roundf(b.y * 30.0) != before:
			moved = true
	if moved:
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(-Vector2.ONE * DARK, Vector2.ONE * DARK * 2.0), Color.BLACK)
	draw_texture_rect(_art, _art_rect, false)
	# The day's light from the hole, falling on the floor.
	var top := Vector2(0.0, -AXES.y)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-HOLE.x, 0.0), top + Vector2(HOLE.x, 0.0),
		top + Vector2(HOLE.x * 2.6, AXES.y * 0.9), top + Vector2(-HOLE.x * 2.6, AXES.y * 0.9)]), SHAFT)
	var cell := Vector2.ONE * STEP
	for b in _beetles:
		var x := roundf(b.x)
		var floor_y := -AXES.y / STEP * sqrt(maxf(0.0, 1.0 - pow(x * STEP / AXES.x, 2.0)))
		var at := Vector2(x, roundf(floor_y - 4.0 - b.y * (WALL / STEP - 10.0)))
		draw_rect(Rect2(at * STEP, Vector2(STEP * 2.0, STEP * 3.0)), BEETLE)
		draw_rect(Rect2((at + Vector2(1.0, 0.0)) * STEP, cell), BEETLE_SHINE)


## The whole room in art pixels: the far wall over the floor's north edge, the floor.
static func _paint(rng: RandomNumberGenerator) -> Image:
	var a := AXES / STEP
	var wall := WALL / STEP
	var size := Vector2i(int(a.x * 2.0) + 8, int(a.y * 2.0 + wall) + 6)
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var middle := Vector2(size.x * 0.5, wall + a.y + 2.0)
	var salt := rng.randi() & 0xffff
	var rots: Array[Vector3] = []
	for i in 7:
		var angle := rng.randf() * TAU
		rots.append(Vector3(cos(angle) * a.x * rng.randf_range(0.55, 0.9), sin(angle) * a.y * rng.randf_range(0.55, 0.9),
			rng.randf_range(3.0, 7.0)))
	for y in size.y:
		for x in size.x:
			var p := Vector2(x + 0.5, y + 0.5) - middle
			var q := (p / a).length()
			var color := Color(0, 0, 0, 0)
			if q < 1.0:
				color = _floor_at(p, q, a, rots, salt, Vector2i(x, y))
			elif p.y < 0.0 and absf(p.x) < a.x:
				# The far wall: from the floor's north edge up `wall`.
				var edge := -a.y * sqrt(maxf(0.0, 1.0 - pow(p.x / a.x, 2.0)))
				var up := edge - p.y
				if up < wall:
					color = _wall_at(p, up, wall, a, salt, Vector2i(x, y))
			if color.a > 0.0:
				image.set_pixel(x, y, color)
	_resin(image, rng, middle, a, wall)
	_roots(image, rng, middle, a, wall)
	_hole(image, middle, a)
	return image


static func _floor_at(p: Vector2, q: float, a: Vector2, rots: Array[Vector3], salt: int, cell: Vector2i) -> Color:
	var noise := NelvarPixelArt.value_noise(cell.x * 0.35, cell.y * 0.35, salt)
	# The year rings round the middle, wavy.
	var ring := q * 15.0 + noise * 0.9
	var level := 0.55 - q * 0.35 + (noise - 0.5) * 0.3
	if fposmod(ring, 1.0) < 0.16:
		return RING
	if q > 0.93:
		return BARK[1] if q > 0.97 else WOOD[0]
	for rot in rots:
		var d := p.distance_to(Vector2(rot.x, rot.y)) / rot.z
		if d < 1.0 + noise * 0.4:
			return NelvarPixelArt.ramp(ROT, 1.0 - d * 0.8, cell)
	return NelvarPixelArt.ramp(WOOD, level, cell)


static func _wall_at(p: Vector2, up: float, wall: float, a: Vector2, salt: int, cell: Vector2i) -> Color:
	# Fibres running up, lit from the hole in the middle; darker high up and at the sides.
	var fibre := NelvarPixelArt.value_noise(cell.x * 0.9, cell.y * 0.08, salt + 7)
	var level := 0.7 - up / wall * 0.5 - absf(p.x) / a.x * 0.35 + (fibre - 0.5) * 0.5
	if up < 1.5:
		return BARK[0]
	var glow := NelvarPixelArt.value_noise(cell.x * 0.2, cell.y * 0.2, salt + 19)
	if glow > 0.8 and up > 4.0:
		return NelvarPixelArt.ramp(ROT, (glow - 0.8) * 5.0, cell)
	return NelvarPixelArt.ramp(BARK, level, cell)


## Streaks of resin down the far wall.
static func _resin(image: Image, rng: RandomNumberGenerator, middle: Vector2, a: Vector2, wall: float) -> void:
	for i in rng.randi_range(5, 8):
		var x := rng.randf_range(-0.85, 0.85) * a.x
		if absf(x) < HOLE.x / STEP + 3.0:
			continue
		var edge := -a.y * sqrt(maxf(0.0, 1.0 - pow(x / a.x, 2.0)))
		var from := edge - rng.randf_range(0.4, 0.95) * wall
		var length := rng.randf_range(6.0, 22.0)
		for k in int(length):
			var p := Vector2i((middle + Vector2(x + sin(k * 0.4) * 0.6, from + k)).floor())
			if p.y >= int(middle.y + edge) - 1 or not Rect2i(Vector2i.ZERO, image.get_size()).has_point(p):
				break
			image.set_pixelv(p, RESIN[2] if k == 0 else (RESIN[1] if k < length * 0.7 else RESIN[0]))


## Roots hanging from the top of the far wall.
static func _roots(image: Image, rng: RandomNumberGenerator, middle: Vector2, a: Vector2, wall: float) -> void:
	for i in rng.randi_range(6, 9):
		var x := rng.randf_range(-0.9, 0.9) * a.x
		var edge := -a.y * sqrt(maxf(0.0, 1.0 - pow(x / a.x, 2.0)))
		var at := middle + Vector2(x, edge - wall + 1.0)
		var length := rng.randf_range(0.2, 0.6) * wall
		for k in int(length):
			at += Vector2(rng.randf_range(-0.6, 0.6), 1.0)
			var p := Vector2i(at.floor())
			if Rect2i(Vector2i.ZERO, image.get_size()).has_point(p):
				image.set_pixelv(p, ROOT[1] if k % 4 == 0 else ROOT[0])


## The hole in the far wall, low over the floor, bright with the day outside.
static func _hole(image: Image, middle: Vector2, a: Vector2) -> void:
	var axes := HOLE / STEP
	var center := middle + Vector2(0.0, -a.y - axes.y - 1.0)
	for y in range(-int(axes.y) - 2, int(axes.y) + 3):
		for x in range(-int(axes.x) - 2, int(axes.x) + 3):
			var d := (Vector2(x, y) / axes).length()
			var p := Vector2i((center + Vector2(x, y)).floor())
			if not Rect2i(Vector2i.ZERO, image.get_size()).has_point(p):
				continue
			if d < 1.0:
				image.set_pixelv(p, NelvarPixelArt.ramp(DAY, 1.0 - d * 0.7 - y / axes.y * 0.15, p))
			elif d < 1.3:
				image.set_pixelv(p, BARK[3] if x > 0 else BARK[2])
