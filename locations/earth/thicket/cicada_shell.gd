class_name NelvarCicadaShell
extends Node2D
## Линька's look in the giant forest (NelvarShed.look): the cast skin of a cicada, many
## times the Wanderer's size, clinging head up to the bark at the foot of a giant, split
## down its back where the one who wore it came out. Amber and half see-through, seen from
## afar by its outline. Its origin is the foot of the bark (sorted among the actors there,
## over the trunk); it is drawn up the bark from it. Shed (set_spent()), it is broken: the
## back burst open, pieces gone, the rest dull.

const STEP := NelvarEarthData.PIXEL
## Left half and the middle column (the right half mirrors it), top to bottom:
## o outline, e eye, b shell, l light, d shade, s the split in the back, . nothing.
const HALF := [
	"........ooo",
	"......oobbl",
	"....ooeebll",
	"o..oeeeobbl",
	"oo.ooeobbbl",
	".oo.oobbbls",
	"..oooobbbls",
	"...obbbblss",
	"..obbbbblss",
	".oobbbbdlss",
	"oo.obbbdlss",
	"o..obbbbdls",
	"o..obbbbbls",
	"...obbbbbls",
	"...odbbbbll",
	"....odbbbbb",
	"...oodddddd",
	"oo..obbbbbl",
	".oo.obbbbbl",
	"..ooodddddd",
	"....obbbbbl",
	".....obbbbl",
	".....oddddd",
	"......obbbl",
	"......obbbl",
	".......oddd",
	"........obl",
	".........oo",
]
const COLORS := {
	"o": Color(0.27, 0.16, 0.07, 0.95),
	"e": Color(0.42, 0.27, 0.12, 0.95),
	"b": Color(0.72, 0.5, 0.24, 0.82),
	"l": Color(0.93, 0.74, 0.42, 0.88),
	"d": Color(0.55, 0.36, 0.16, 0.85),
	"s": Color(0.16, 0.1, 0.05, 0.9),
}
## The light comes from the upper left: the right half is this much darker.
const RIGHT_SHADE := 0.86

## [cell position, colour], in the order drawn.
var _cells: Array[Array] = []
var _spent := false
var _seed := 0


func setup(appearance_seed: int) -> void:
	_seed = appearance_seed
	_build()


func set_spent() -> void:
	_spent = true
	_build()


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	_cells.clear()
	var rows := HALF.size()
	var middle: int = (HALF[0] as String).length() - 1
	for y in rows:
		var row: String = HALF[y]
		for x in range(-middle, middle + 1):
			var symbol := row[middle - absi(x)]
			if symbol == ".":
				continue
			var color: Color = COLORS[symbol]
			if x > 0:
				color = Color(color.r * RIGHT_SHADE, color.g * RIGHT_SHADE, color.b * RIGHT_SHADE, color.a)
			# A little unevenness, so it is a thing that lived and not a stamp.
			var tone := rng.randf_range(-0.04, 0.04)
			color = Color(color.r + tone, color.g + tone, color.b + tone * 0.5, color.a)
			if _spent:
				# Broken: the back burst wide, pieces fallen off, dull and dry.
				if symbol == "l" and absi(x) <= 1 or rng.randf() < 0.16:
					continue
				if symbol == "l":
					color = COLORS["s"]
				color = Color(color.r * 0.88, color.g * 0.84, color.b * 0.8, color.a)
			_cells.append([Vector2(x * STEP - STEP * 0.5, (y - rows) * STEP), color])
	queue_redraw()


func _draw() -> void:
	for cell in _cells:
		draw_rect(Rect2(cell[0], Vector2(STEP, STEP)), cell[1])
