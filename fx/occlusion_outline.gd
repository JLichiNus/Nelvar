class_name NelvarOcclusionOutline
extends CanvasGroup
## Контур персонажа там, где его закрывает препятствие (например, крона дерева).
##
## Узел кладётся внутрь персонажа. Поверх всех слоёв он рисует копию спрайтов
## из sources, а шейдер оставляет от неё только контур с лёгкой заливкой — и лишь
## на пикселях препятствий, которые стоят перед персонажем по Y-сортировке
## (их основание ниже, чем у родителя). Препятствия сообщают о себе через
## add_occluder()/remove_occluder(). Поддерживаются Sprite2D без region/hframes,
## AnimatedSprite2D и узлы, которые рисуют себя сами: у такого источника есть
## outline_rect() -> Rect2 (где он рисуется, в своих координатах) и
## draw_outline(on: CanvasItem) — рисует на `on` свой силуэт в своих координатах
## (так обводятся гейзеры островов).

const MAX_OCCLUDERS := 6
const GRID_CELL := 256.0
const OUTLINE_SHADER := preload("res://fx/occlusion_outline.gdshader")
## Персонаж дальше этого от края экрана (мировые пиксели) не ищет препятствий:
## его контур всё равно не виден.
const SCREEN_MARGIN := 160.0
const _NO_OCCLUDERS: Array = []


class Occluder:
	var node: Node2D
	var texture: Texture2D
	## Прямоугольник текстуры в мировых координатах.
	var rect: Rect2


# Препятствия неподвижны, поэтому раскладываются по клеткам мира один раз.
static var _grid := {}
static var _occluders := {}
# Видимая часть мира: одна на кадр и холст, её делят все персонажи.
static var _screen := Rect2()
static var _screen_frame := -1
static var _screen_canvas := RID()

@export var sources: Array[Node2D] = []
@export var outline_color := Color(1.0, 1.0, 1.0, 0.9)
@export var fill_color := Color(1.0, 1.0, 1.0, 0.12)
## Толщина контура в мировых пикселях.
@export var outline_width: float = 3.0

var _silhouette: Node2D
var _shader_material: ShaderMaterial
var _texture_params: Array[StringName] = []
var _rect_params: Array[StringName] = []
## Препятствия этого кадра; массив переиспользуется.
var _found: Array[Occluder] = []
## Препятствия, чьи uniform'ы сейчас стоят в материале: ставятся только изменившиеся.
var _shown: Array[Occluder] = []


static func add_occluder(node: Node2D, texture: Texture2D, rect: Rect2) -> void:
	remove_occluder(node)
	# A map drawn off screen (the next map made ahead, in a SubViewport) hides nobody here.
	if node.is_inside_tree() and node.get_viewport() != node.get_tree().root:
		return
	var occluder := Occluder.new()
	occluder.node = node
	occluder.texture = texture
	occluder.rect = rect
	_occluders[node] = occluder
	for cell in _cells(rect):
		if not _grid.has(cell):
			_grid[cell] = []
		_grid[cell].append(occluder)


static func remove_occluder(node: Node2D) -> void:
	var occluder: Occluder = _occluders.get(node)
	if occluder == null:
		return
	_occluders.erase(node)
	for cell in _cells(occluder.rect):
		var list: Array = _grid.get(cell, [])
		list.erase(occluder)
		if list.is_empty():
			_grid.erase(cell)


static func _cells(rect: Rect2) -> Array[Vector2i]:
	var from := Vector2i((rect.position / GRID_CELL).floor())
	var to := Vector2i((rect.end / GRID_CELL).floor())
	var cells: Array[Vector2i] = []
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			cells.append(Vector2i(x, y))
	return cells


func _ready() -> void:
	# Над деревьями и остальными актёрами, но в том же мировом пространстве.
	z_as_relative = false
	z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	fit_margin = outline_width * 2.0 + 2.0
	clear_margin = fit_margin
	_shader_material = ShaderMaterial.new()
	_shader_material.shader = OUTLINE_SHADER
	_shader_material.set_shader_parameter("outline_color", outline_color)
	_shader_material.set_shader_parameter("fill_color", fill_color)
	_shader_material.set_shader_parameter("outline_width", outline_width)
	material = _shader_material
	for i in MAX_OCCLUDERS:
		_texture_params.append(StringName("occluder_texture_%d" % i))
		_rect_params.append(StringName("occluder_rect_%d" % i))
	_silhouette = Node2D.new()
	_silhouette.name = "Silhouette"
	_silhouette.draw.connect(_draw_silhouette)
	add_child(_silhouette)
	visible = false


func _process(_delta: float) -> void:
	var owner_node := get_parent() as Node2D
	# A map drawn off screen (the next map made ahead) outlines nothing: the occluders are
	# the shown map's.
	if owner_node == null or _grid.is_empty() or get_viewport() != get_tree().root \
			or not _on_screen(owner_node.global_position):
		visible = false
		return
	_find_occluders(owner_node.global_position.y)
	# Пустая группа всё равно стоила бы отдельного буфера — прячем её целиком.
	visible = not _found.is_empty()
	if not visible:
		return
	if _found.size() != _shown.size():
		_shader_material.set_shader_parameter(&"occluder_count", _found.size())
	for i in _found.size():
		var occluder := _found[i]
		if i < _shown.size() and _shown[i] == occluder:
			continue
		_shader_material.set_shader_parameter(_texture_params[i], occluder.texture)
		_shader_material.set_shader_parameter(_rect_params[i], Vector4(
			occluder.rect.position.x, occluder.rect.position.y,
			occluder.rect.size.x, occluder.rect.size.y))
	_shown.assign(_found)
	_silhouette.queue_redraw()


func _on_screen(at: Vector2) -> bool:
	var frame := Engine.get_process_frames()
	var canvas := get_canvas()
	if frame != _screen_frame or canvas != _screen_canvas:
		_screen = (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(SCREEN_MARGIN)
		_screen_frame = frame
		_screen_canvas = canvas
	return _screen.has_point(at)


# Препятствия перед персонажем (depth — Y его основания) — в _found.
func _find_occluders(depth: float) -> void:
	_found.clear()
	var bounds := _sources_rect()
	if not bounds.has_area():
		return
	var from := Vector2i((bounds.position / GRID_CELL).floor())
	var to := Vector2i((bounds.end / GRID_CELL).floor())
	for y in range(from.y, to.y + 1):
		for x in range(from.x, to.x + 1):
			for occluder: Occluder in _grid.get(Vector2i(x, y), _NO_OCCLUDERS):
				# Большое препятствие лежит в нескольких клетках.
				if _found.has(occluder):
					continue
				# Реестр статический и переживает смену сцены — забытая запись не должна ронять игру.
				if not is_instance_valid(occluder.node):
					continue
				if occluder.node.global_position.y > depth and occluder.rect.intersects(bounds):
					_found.append(occluder)
	if _found.size() > MAX_OCCLUDERS:
		# Важнее всего те, что закрывают большую часть персонажа.
		_found.sort_custom(func(a: Occluder, b: Occluder) -> bool:
			return _area(a.rect.intersection(bounds)) > _area(b.rect.intersection(bounds)))
		_found.resize(MAX_OCCLUDERS)


func _sources_rect() -> Rect2:
	var bounds := Rect2()
	var first := true
	for source in sources:
		if not is_instance_valid(source) or not source.is_visible_in_tree():
			continue
		var rect: Rect2
		if source.has_method(&"draw_outline"):
			rect = source.get_global_transform() * (source.call(&"outline_rect") as Rect2)
		else:
			var texture := _source_texture(source)
			if texture == null:
				continue
			rect = source.get_global_transform() * _source_rect(source, texture, false)
		bounds = rect if first else bounds.merge(rect)
		first = false
	return bounds


func _draw_silhouette() -> void:
	var into_local := _silhouette.get_global_transform().affine_inverse()
	for source in sources:
		if not is_instance_valid(source) or not source.is_visible_in_tree():
			continue
		_silhouette.draw_set_transform_matrix(into_local * source.get_global_transform())
		if source.has_method(&"draw_outline"):
			source.call(&"draw_outline", _silhouette)
			continue
		var texture := _source_texture(source)
		if texture == null:
			continue
		_silhouette.draw_texture_rect(texture, _source_rect(source, texture, true), false)
	_silhouette.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _source_texture(source: Node2D) -> Texture2D:
	if source is AnimatedSprite2D:
		var sprite := source as AnimatedSprite2D
		if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(sprite.animation):
			return null
		return sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if source is Sprite2D:
		return (source as Sprite2D).texture
	return null


# Как у Sprite2D: отрицательный размер прямоугольника отражает текстуру на месте.
# source — Sprite2D или AnimatedSprite2D (у других _source_texture() даёт null).
static func _source_rect(source: Node2D, texture: Texture2D, with_flip: bool) -> Rect2:
	var size := texture.get_size()
	var offset: Vector2
	var centered: bool
	var flip_h: bool
	var flip_v: bool
	var sprite := source as Sprite2D
	if sprite != null:
		offset = sprite.offset
		centered = sprite.centered
		flip_h = sprite.flip_h
		flip_v = sprite.flip_v
	else:
		var animated := source as AnimatedSprite2D
		offset = animated.offset
		centered = animated.centered
		flip_h = animated.flip_h
		flip_v = animated.flip_v
	if centered:
		offset -= size / 2.0
	if with_flip and flip_h:
		size.x = -size.x
	if with_flip and flip_v:
		size.y = -size.y
	return Rect2(offset, size)


static func _area(rect: Rect2) -> float:
	return rect.size.x * rect.size.y
