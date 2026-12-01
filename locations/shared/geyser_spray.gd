@abstract
class_name NelvarGeyserSpray
extends Node2D
## What a map's geysers throw up, drawn over everything that stands (NelvarCaveGeysers,
## NelvarGeysers): puffs that rise and drift with the wind — pixel discs lit from the upper
## right, as NelvarSmoke's — and drops thrown up on arcs that fall back. All on the world's
## art pixel grid. A map's geysers fill them in _process and call _advance().

const STEP := NelvarPixelArt.PIXEL
## Gravity of the drops, world units per second squared.
const GRAVITY := 520.0


class Puff:
	var position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var radius := 3.0
	var grow := 6.0
	var age := 0.0
	var life := 1.6
	## Which of the map's palettes it is drawn in.
	var palette := 0


class Drop:
	var position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var height := 0.0
	var lift := 0.0
	var age := 0.0


## The shared clock (the map's main): the geysers' cycles follow it.
var clock := 0.0
## Eruptions drawn so far (the tests count them).
var columns := 0

var _puffs: Array[Puff] = []
var _drops: Array[Drop] = []
## Vector2i(palette, radius) -> the puff's texture.
var _textures := {}
var _max_radius := 2
var _rng := RandomNumberGenerator.new()
## Something was drawn last frame.
var _drawing := false


## How opaque a puff is drawn with `fade` (1 new .. 0 gone) of its life left.
@abstract func _puff_alpha(puff: Puff, fade: float) -> float


## One drop where it is now, `at` on the art pixel grid.
@abstract func _draw_drop(drop: Drop, at: Vector2) -> void


## A drop came down (it is gone after this).
func _landed(_drop: Drop) -> void:
	pass


## Drawn under the puffs (the ice's boiling pools).
func _draw_under() -> void:
	pass


## Bakes the puffs of every palette (each dark to light) up to `max_radius` art pixels.
func _bake_puffs(palettes: Array, max_radius: int) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_max_radius = max_radius
	for palette_index in palettes.size():
		for r in range(2, max_radius + 1):
			_textures[Vector2i(palette_index, r)] = NelvarSmoke.bake_puff(r, palettes[palette_index], 0.2)


## How many of something happen this frame at `rate` (fractions by chance).
func _count(rate: float) -> int:
	var whole := int(rate)
	return whole + (1 if _rng.randf() < rate - whole else 0)


## Moves the puffs (towards `drift`) and the drops on by `delta`, drops the spent ones and
## redraws while anything shows (`more`: something of the map's own, the ice's bubbles).
func _advance(delta: float, drift: Vector2, more := false) -> void:
	var kept := 0
	for puff in _puffs:
		puff.age += delta
		if puff.age >= 0.0:
			if puff.age >= puff.life:
				continue
			puff.velocity = puff.velocity.lerp(drift, minf(1.0, delta * 1.6))
			puff.position += puff.velocity * delta
			puff.radius = minf(puff.radius + puff.grow * delta, _max_radius)
		_puffs[kept] = puff
		kept += 1
	_puffs.resize(kept)
	kept = 0
	for drop in _drops:
		drop.age += delta
		drop.lift -= GRAVITY * delta
		drop.height += drop.lift * delta
		drop.position += drop.velocity * delta
		if drop.height <= 0.0 and drop.lift < 0.0:
			_landed(drop)
			continue
		_drops[kept] = drop
		kept += 1
	_drops.resize(kept)
	# Redrawn while there is anything to draw, and once more to clear the last of it.
	var busy := more or not (_puffs.is_empty() and _drops.is_empty())
	if busy or _drawing:
		_drawing = busy
		queue_redraw()


func _draw() -> void:
	_draw_under()
	for puff in _puffs:
		if puff.age < 0.0:
			continue
		var r := clampi(roundi(puff.radius), 2, _max_radius)
		var at := (puff.position / STEP).floor() * STEP - Vector2.ONE * r * STEP
		var alpha := _puff_alpha(puff, 1.0 - puff.age / puff.life)
		draw_texture_rect(_textures[Vector2i(puff.palette, r)], Rect2(at, Vector2.ONE * (r * 2 + 1) * STEP),
			false, Color(1, 1, 1, alpha))
	for drop in _drops:
		_draw_drop(drop, ((drop.position - Vector2(0.0, drop.height)) / STEP).floor() * STEP)
