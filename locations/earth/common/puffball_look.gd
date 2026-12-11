class_name NelvarPuffballLook
extends RefCounted
## The look of a puffball, on the map's pixel grid (NelvarPixelArt.PIXEL): whole (a pale
## ball with fine warts and a little mouth on top), or burst (a crumpled brown skin). The
## giant forest's puffballs are painted with it, and the Mushroom that passes for one: its
## poses (State past BURST) are the same ball squashed, swollen, with a dark band and an
## open mouth. Asleep the Mushroom is painted WHOLE, so it cannot be told from a puffball.
##
## The grain and the dithering follow the world grid: a look is painted for the spot
## (`origin`) it stands on. Pure pixel work: safe from a worker thread.

const STEP := NelvarPixelArt.PIXEL
const PUFF: Array[Color] = [Color8(150, 140, 110), Color8(196, 186, 156), Color8(226, 220, 196), Color8(246, 242, 228)]
const PUFF_SKIN: Array[Color] = [Color8(88, 70, 48), Color8(124, 102, 72), Color8(160, 138, 102)]
const HOLLOW_DARK := Color8(30, 20, 16)
## The burst skin's outline (NelvarEarthPainter.OUTLINE).
const OUTLINE := Color8(26, 50, 40)
## The yellow dust of a Mushroom about to shoot (NelvarSporeClouds.JET).
const DUST: Array[Color] = [Color8(170, 146, 70), Color8(204, 180, 98), Color8(232, 214, 140)]

enum State {
	WHOLE,
	BURST,
	## The Mushroom waking: squatting, stretched up, spores out of its mouth.
	WAKE_LOW,
	WAKE_HIGH,
	WAKE_JET,
	## Awake: a dark band round it, the mouth a dark slit; two frames of breath.
	AWAKE,
	AWAKE_BREATH,
	## Swollen before a volley, yellow dust at the mouth.
	AIM,
	## Shrunk and wrinkled before its cloud.
	PUFF,
	## Let out: the burst skin with the band's pale frill.
	DEFLATED,
}


## The look of a puffball of `radius` (world units) standing at `origin`, its `seed`.
static func paint(origin: Vector2, radius: float, seed: int, state: int) -> NelvarSpriteArt:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var r := radius / STEP
	var bounds := Rect2(-r * 1.3 - 4.0, -r * 2.2 - 5.0, r * 2.6 + 8.0, r * 2.6 + 8.0)
	if state != State.WHOLE and state != State.BURST:
		# Room to swell and stretch.
		bounds = Rect2(-r * 1.6 - 4.0, -r * 2.8 - 7.0, r * 3.2 + 8.0, r * 2.8 + 12.0)
	var canvas := NelvarSpriteCanvas.new(origin, bounds)
	canvas.shadow(Vector2(-1.0, 0.5), Vector2(r * 1.05, r * 0.3 + 0.5))
	if state == State.BURST or state == State.DEFLATED:
		_skin(canvas, rng, r, state == State.DEFLATED)
		return NelvarSpriteArt.from_canvas(canvas)
	var shape := Vector2.ONE
	match state:
		State.WAKE_LOW:
			shape = Vector2(1.14, 0.74)
		State.WAKE_HIGH:
			shape = Vector2(0.9, 1.2)
		State.AWAKE_BREATH:
			shape = Vector2(0.97, 1.05)
		State.AIM:
			shape = Vector2(1.2, 1.18)
		State.PUFF:
			shape = Vector2(1.1, 0.68)
	var axes := Vector2(r, r * 0.92) * shape
	# The ball keeps its foot on the ground where WHOLE has it (centred r·0.95 up).
	var center := Vector2(0.0, -r * 0.95) if shape == Vector2.ONE else Vector2(0.0, -r * 0.03 - axes.y)
	var ball := NelvarSpriteCanvas.make_blob(rng, center, axes, 0.05, 0.12, 2.0, 0.06)
	canvas.blob(ball, PUFF)
	var awake := state == State.AWAKE or state == State.AWAKE_BREATH or state == State.AIM or state == State.PUFF
	var inner := canvas.interior()
	for i in int(inner.size() * 0.06):
		var p := inner[rng.randi_range(0, inner.size() - 1)]
		var light := rng.randf() < 0.6
		if awake:
			canvas.image.set_pixelv(p, PUFF_SKIN[1] if light else PUFF[0])
		else:
			canvas.image.set_pixelv(p, PUFF[0] if light else PUFF[3])
	if state == State.PUFF:
		_wrinkles(canvas, center, axes)
	if awake:
		_band(canvas, center, axes)
	canvas.outline_silhouette(PUFF_SKIN[0], 0.42)
	var top := center.y - axes.y
	if not awake:
		# The little mouth at the top it bursts from.
		canvas.put_at(Vector2(0.0, -r * 1.82 if shape == Vector2.ONE else top + r * 0.05), PUFF_SKIN[1], 0.4)
	else:
		_slit(canvas, top, r, state == State.PUFF)
	if state == State.WAKE_JET:
		_puff_of(canvas, Vector2(0.0, top - 2.0), PUFF, 2.2)
	elif state == State.AIM:
		_puff_of(canvas, Vector2(0.0, top - 1.5), DUST, 1.8)
	return NelvarSpriteArt.from_canvas(canvas)


## The burst skin; `frill`: with the pale frill of the Mushroom's band round its foot.
static func _skin(canvas: NelvarSpriteCanvas, rng: RandomNumberGenerator, r: float, frill: bool) -> void:
	var skin := NelvarSpriteCanvas.make_blob(rng, Vector2(0.0, -r * 0.35), Vector2(r * 0.95, r * 0.4), -0.1, 0.4, 2.0, 0.25)
	canvas.blob(skin, PUFF_SKIN)
	for y in range(-int(r * 0.25) - 1, 1):
		for x in range(-int(r * 0.3), int(r * 0.3) + 1):
			if Vector2(x / (r * 0.3), y / (r * 0.18)).length() < 1.0:
				canvas.put_at(Vector2(x, y - r * 0.55), HOLLOW_DARK, 0.1)
	if frill:
		# A ragged pale ring round the foot, every other pixel hanging a little lower.
		var half := int(r * 0.9)
		for x in range(-half, half + 1):
			var at := Vector2(x, -r * 0.05 + (1 if (x & 1) == 0 else 0))
			canvas.put_at(at, PUFF[2] if absf(x) < r * 0.5 else PUFF[1], 0.6)
	canvas.outline_silhouette(OUTLINE, 0.45)


## The dark band round the lower part of an awake Mushroom, its lower edge ragged.
static func _band(canvas: NelvarSpriteCanvas, center: Vector2, axes: Vector2) -> void:
	var from := center.y + axes.y * 0.28
	var to := center.y + axes.y * 0.52
	for y in canvas.size.y:
		for x in canvas.size.x:
			if not canvas.is_body(x, y):
				continue
			var at := canvas.center_of(x, y)
			var drop := 1.0 if (canvas.grid.x + x) % 3 == 0 else 0.0
			if at.y >= from and at.y <= to + drop:
				var lit := at.x > axes.x * 0.35 and at.y < (from + to) * 0.5
				canvas.image.set_pixel(x, y, PUFF_SKIN[1] if lit else PUFF_SKIN[0])


## The mouth open in a dark slit (pinched shut while it shrinks before its cloud).
static func _slit(canvas: NelvarSpriteCanvas, top: float, r: float, pinched: bool) -> void:
	var half := 0 if pinched else maxi(1, int(r * 0.18))
	for x in range(-half - 1, half + 2):
		canvas.put_at(Vector2(x, top + r * 0.05), PUFF_SKIN[0], 0.2)
	for x in range(-half, half + 1):
		canvas.put_at(Vector2(x, top + r * 0.05 + 1.0), HOLLOW_DARK, 0.1)
		if not pinched:
			canvas.put_at(Vector2(x, top + r * 0.05 + 2.0), HOLLOW_DARK, 0.1)


## Creases down the shrunk ball.
static func _wrinkles(canvas: NelvarSpriteCanvas, center: Vector2, axes: Vector2) -> void:
	for side: float in [-0.55, -0.15, 0.3, 0.65]:
		for k in int(axes.y * 1.2):
			var at := center + Vector2(side * axes.x + (k % 2) * 0.6, -axes.y * 0.75 + k)
			var p := canvas.pixel(at)
			if canvas.is_body(p.x, p.y):
				canvas.image.set_pixel(p.x, p.y, PUFF_SKIN[2] if side > 0.2 else PUFF_SKIN[1])


## A little cloud of `colors` over the mouth: spores, dust.
static func _puff_of(canvas: NelvarSpriteCanvas, at: Vector2, colors: Array[Color], size: float) -> void:
	for y in range(-int(size) - 1, int(size) + 2):
		for x in range(-int(size * 1.4) - 1, int(size * 1.4) + 2):
			var d := Vector2(x / (size * 1.4), y / size).length()
			if d > 1.0:
				continue
			var p := canvas.pixel(at + Vector2(x, y))
			if canvas.is_body(p.x, p.y):
				continue
			var level := clampf(0.8 - d * 0.6 - y * 0.08, 0.0, 0.999)
			if d > 0.75 and NelvarPixelArt.bayer(canvas.grid + p) < 8:
				continue
			canvas.put(p.x, p.y, canvas.ramp(colors, level, p.x, p.y), 1.0)
