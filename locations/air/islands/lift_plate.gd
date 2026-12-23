class_name NelvarLiftPlate
extends Node2D
## The hub's plate of Тайник on the islands (GDD §3.9, NelvarSkyPipe): the middle of the hub is the
## back of a creature asleep under it, a wide oval plate of the islands' lavender rock, ridged
## like a spine, the dead vent its blowhole in the middle. A ring of boulders (`Socket`, a node
## of its own: it stays on the hub) holds it. While any earth spout runs, it breathes a little
## vapour; each one stopped (`wake`) it breathes harder. As the vent wakes it shakes (`shake`),
## then breaks loose (`loose`): it hangs a little over its socket, bobbing, dust falling off its
## rim, a dark gap under it. The map lifts it with the Wanderer on it (`height`, then `docked_up`
## on the upper island's level) and lowers it back.
##
## Drawn flat under the actors at its ground point (`position`: the vent, or the arrival on the
## upper island), `height` up the screen; over the upper level while it is up there or carries
## one (`aloft`).

const STEP := NelvarPixelArt.PIXEL
## Its half axes (art px), how thick its rim shows as it hangs, how high it hangs loose.
const HALF := Vector2(18.0, 10.0)
const RIM := 3
const HOVER := 5.0
## Feet within this share of its oval stand on it.
const STAND := 0.88
## Its z over the upper island's level (islands_main SKY_Z + 1): over that level's ground and the
## haze on the level below, under what stands up there and the Wanderer.
const ALOFT_Z := 51
const STONE := NelvarPropPainter.STONE
const STONE_OUTLINE := NelvarPropPainter.STONE_OUTLINE
const STONE_CRACK := NelvarPropPainter.STONE_CRACK
const RIM_SHADE: Array[Color] = [Color("3c3650"), Color("4e4864"), Color("625a78")]
const BLOWHOLE := Color("1c1824")
const BLOWHOLE_LIP := Color("3a3448")
const GAP := Color(0.08, 0.07, 0.12, 0.85)
const VAPOUR := Color(0.93, 0.96, 1.0, 0.55)
const DUST := Color("b6aec4")

## How awake (0..1: a share of the earth spouts stopped), how hard it shakes (0..1), whether it
## is loose, how high it is carried (world units up the screen), whether it rests up there.
var wake := 0.0
var shake := 0.0
var loose := false
var height := 0.0
var aloft := false:
	set(value):
		aloft = value
		z_index = ALOFT_Z if value else -1
var docked_up := false
## The ring of boulders it sits in on the hub.
var socket: Socket

var _time := 0.0
var _salt := 0
var _top: ImageTexture
var _rim: ImageTexture
var _corner := Vector2i.ZERO
var _notifier: VisibleOnScreenNotifier2D


## Call with `position` set (the vent, on the pixel grid).
func setup(appearance_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = appearance_seed
	_salt = rng.randi() & 0xffff
	_bake()
	socket = Socket.new()
	socket.name = "PlateSocket"
	socket.position = position
	socket.plate = self
	socket.bake(rng, Vector2i((position / STEP).floor()))


func _ready() -> void:
	z_index = -1
	_notifier = VisibleOnScreenNotifier2D.new()
	_notifier.rect = Rect2(-(HALF + Vector2(4.0, 4.0)) * STEP - Vector2(0.0, 4000.0),
		(HALF + Vector2(4.0, 4.0)) * STEP * 2.0 + Vector2(0.0, 4000.0))
	add_child(_notifier)


## True when feet at `point` stand on it.
func carries(point: Vector2) -> bool:
	var local := (point - global_position) / (HALF * STEP)
	return local.length() < STAND


func _process(delta: float) -> void:
	_time += delta
	if aloft or _notifier == null or _notifier.is_on_screen():
		queue_redraw()
		if is_instance_valid(socket):
			socket.queue_redraw()


## How high it is drawn now (world units): carried, or hanging loose and bobbing.
func lift() -> float:
	var bob := (HOVER + sin(_time * 2.2) * 1.5) * STEP if loose else 0.0
	return height + bob


func _shift() -> float:
	return roundf(randf_range(-1.0, 1.0) * shake) * STEP if shake > 0.0 else 0.0


func _draw() -> void:
	var up := roundf(lift() / STEP) * STEP
	var at := Vector2(_shift(), -up)
	if up > 0.0:
		_draw_tex(_rim, at)
	_draw_tex(_top, at)
	_draw_breath(at)
	if loose and height <= 0.0:
		# Dust trickling off its rim.
		for k in 5:
			var phase := fposmod(_time * 0.7 + k * 0.37, 1.0)
			var x := (k - 2) * HALF.x * 0.42 * STEP
			var y := HALF.y * 0.7 * STEP - up + phase * up * 1.0
			draw_rect(Rect2((Vector2(x, y) / STEP).floor() * STEP, Vector2(STEP, STEP)), Color(DUST, 1.0 - phase))


func _draw_tex(texture: Texture2D, at: Vector2) -> void:
	draw_texture_rect(texture, Rect2(Vector2(_corner) * STEP + at, texture.get_size() * STEP), false)


## Vapour out of the blowhole: a wisp asleep, more as it wakes, a steady breath loose.
func _draw_breath(at: Vector2) -> void:
	var count := 2 + roundi(wake * 6.0) + (4 if loose else 0)
	for k in count:
		var phase := fposmod(_time * (0.5 + wake * 0.6) + k / float(count), 1.0)
		var drift := sin(_time * 1.7 + k * 2.1) * 2.0
		var pos := at + Vector2(drift + (k % 3 - 1), -1.0 - phase * (8.0 + wake * 10.0)) * STEP
		draw_rect(Rect2((pos / STEP).floor() * STEP, Vector2(STEP, STEP)), Color(VAPOUR, VAPOUR.a * (1.0 - phase)))


# --- Baking ------------------------------------------------------------------------------

## The plate's top (lit from the upper right, its spine of ridges down the middle, the blowhole)
## and its rim (the rock's thickness, seen as it hangs).
func _bake() -> void:
	var reach := Vector2i(ceili(HALF.x) + 1, ceili(HALF.y) + 1)
	_corner = -reach
	var size := Vector2i(reach.x * 2 + 1, reach.y * 2 + 1 + RIM)
	var grid := Vector2i((position / STEP).floor()) + _corner
	var top := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var rim := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var light := NelvarPixelArt.LIGHT
	for y in size.y:
		for x in size.x:
			var at := Vector2(x + _corner.x, y + _corner.y) + Vector2(0.5, 0.5)
			var cell := grid + Vector2i(x, y)
			var local := at / HALF
			var d := local.length()
			if d <= 1.0:
				var nz := sqrt(maxf(0.0, 1.0 - d * d)) * 0.6 + 0.4
				var lit := local.x * light.x * 0.5 + local.y * light.y * 0.5 + nz * light.z
				var grain := NelvarPixelArt.value_noise(cell.x * 0.5, cell.y * 0.5, _salt) - 0.5
				var color := NelvarPixelArt.ramp(STONE, 0.25 + 0.55 * lit + grain * 0.25, cell)
				# The spine: knuckles down its middle, ribs off them to the sides.
				var knuckle := fposmod(at.y + 1.0, 4.0)
				if absf(at.x) < 1.6 and knuckle < 2.0:
					color = NelvarPixelArt.ramp(STONE, 0.95, cell)
				elif absf(at.x) < 2.2 and knuckle >= 2.0 and knuckle < 3.0:
					color = STONE_CRACK
				elif absf(at.x) > 3.0 and d < 0.86 and absi(roundi(at.y + absf(at.x) * 0.35) % 4) == 0:
					color = STONE_CRACK if at.x < 0.0 else NelvarPixelArt.ramp(STONE, 0.2 + 0.5 * lit, cell)
				# The blowhole, a dark slit with a lip, under the spine's middle.
				var hole := Vector2(at.x / 2.6, (at.y - 1.0) / 1.4).length()
				if hole < 1.0:
					color = BLOWHOLE
				elif hole < 1.5:
					color = BLOWHOLE_LIP
				if d > 0.93:
					color = STONE_OUTLINE
				top.set_pixel(x, y, color)
			# The rim: the oval moved down RIM rows, where the top does not cover it.
			var below := Vector2(at.x, at.y) / HALF
			for k in range(1, RIM + 1):
				var raised := Vector2(at.x, at.y - k) / HALF
				if raised.length() <= 1.0 and below.length() > 1.0 - 0.001:
					var shade := RIM_SHADE[clampi(2 - k + (1 if at.x > 0.0 else 0), 0, 2)]
					rim.set_pixel(x, y, STONE_OUTLINE if k == RIM else shade)
					break
	_top = ImageTexture.create_from_image(top)
	_rim = ImageTexture.create_from_image(rim)


## The ring of boulders round the plate's socket on the hub, the gap round the plate (dark as it
## breaks loose) and, the plate gone up, the empty socket. Flat under the actors, it stays.
class Socket:
	extends Node2D

	var plate: NelvarLiftPlate
	var _ring: ImageTexture
	var _corner := Vector2i.ZERO

	func _ready() -> void:
		z_index = -1

	func bake(rng: RandomNumberGenerator, grid_at: Vector2i) -> void:
		var half := NelvarLiftPlate.HALF
		var rocks: Array[Array] = []
		var count := 15
		for k in count:
			var angle := TAU * (k + rng.randf_range(-0.3, 0.3)) / count
			var radius := rng.randf_range(2.4, 3.8)
			var ring := Vector2(cos(angle), sin(angle)) * (half + Vector2(radius * 0.8 + 1.5, radius * 0.45 + 1.0))
			rocks.append([ring, radius, rng.randf_range(0.0, 64.0)])
		var reach := Vector2i(ceili(half.x + 10.0), ceili(half.y + 8.0))
		_corner = -reach
		var size := reach * 2 + Vector2i.ONE
		var grid := grid_at + _corner
		var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
		for rock: Array in rocks:
			_rock(image, rock[0], rock[1], rock[2], grid)
		_ring = ImageTexture.create_from_image(image)

	func _draw() -> void:
		var half := NelvarLiftPlate.HALF
		var gone := plate == null or plate.height > 0.0 or plate.docked_up
		var gap := 1.0 if gone else (0.0 if not plate.loose else 1.0)
		if gone or plate.loose or plate.wake > 0.0:
			# The socket: dark where the plate is away or hangs, a hairline seam as it wakes.
			for y in range(-ceili(half.y) - 1, ceili(half.y) + 2):
				for x in range(-ceili(half.x) - 1, ceili(half.x) + 2):
					var d := (Vector2(x, y) + Vector2(0.5, 0.5)) / (half + Vector2.ONE)
					var r := d.length()
					if r > 1.0:
						continue
					if gap > 0.0 or r > 0.92:
						var color := NelvarLiftPlate.GAP
						if not gone and not plate.loose:
							color.a *= plate.wake
						draw_rect(Rect2(Vector2(x, y) * STEP, Vector2(STEP, STEP)), color)
		draw_texture_rect(_ring, Rect2(Vector2(_corner) * STEP, _ring.get_size() * STEP), false)

	func _rock(image: Image, foot: Vector2, radius: float, phase: float, grid: Vector2i) -> void:
		var axes := Vector2(radius, radius * 0.78)
		var middle := foot + Vector2(0.0, -radius * 0.32)
		var body := {}
		var light := NelvarPixelArt.LIGHT
		for y in range(floori(middle.y - axes.y * 1.2), ceili(middle.y + axes.y * 1.2) + 1):
			for x in range(floori(middle.x - axes.x * 1.2), ceili(middle.x + axes.x * 1.2) + 1):
				var at := Vector2(x, y) + Vector2(0.5, 0.5)
				var local := NelvarPixelArt.in_wobbly(at, middle, axes, Vector2(phase, phase * 0.7), 0.14, 0.62)
				if local.x == INF:
					continue
				var nz := sqrt(maxf(0.0, 1.0 - local.length_squared()))
				body[Vector2i(x, y)] = 0.32 + 0.52 * (local.x * light.x + local.y * light.y + nz * light.z)
		for cell: Vector2i in body:
			var px := cell - _corner
			if px.x < 0 or px.y < 0 or px.x >= image.get_width() or px.y >= image.get_height():
				continue
			var edge := false
			for side: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				if not body.has(cell + side):
					edge = true
			var world_cell := grid + px
			image.set_pixelv(px, NelvarLiftPlate.STONE_OUTLINE if edge
				else NelvarPixelArt.ramp(NelvarLiftPlate.STONE, body[cell], world_cell))
