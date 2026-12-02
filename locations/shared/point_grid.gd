class_name NelvarPointGrid
extends RefCounted
## Things filed by the cell of their point, for a generator's "what is near here" while it
## places them (the crater's, the cave's and the thicket's things).

var _cell := 1.0
var _cells := {}


func _init(cell: float) -> void:
	_cell = cell


func clear() -> void:
	_cells.clear()


func add(item: Variant, point: Vector2) -> void:
	var key := Vector2i((point / _cell).floor())
	if not _cells.has(key):
		_cells[key] = []
	_cells[key].append(item)


## Everything filed in the cells within `reach` of the point (some further: whole cells).
func nearby(point: Vector2, reach: float) -> Array:
	var result := []
	var from := Vector2i(((point - Vector2.ONE * reach) / _cell).floor())
	var to := Vector2i(((point + Vector2.ONE * reach) / _cell).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			result.append_array(_cells.get(Vector2i(x, y), []))
	return result
