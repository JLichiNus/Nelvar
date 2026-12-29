class_name NelvarFallingIsland
extends Node2D
## One island of the map as the reality tears (NelvarIslandsExpulsion), drawn in place of
## NelvarWorldView's picture of it: it cracks where it will break (falling_island.gdshader), it
## shakes, then it sinks into the clouds with all that stands on it.
##
## The eye is HEIGHT over the islands: what sinks grows smaller toward the middle of the view, as
## the sea of clouds under it does with the camera, and is lost in the clouds where they are.
##
## Freed at any moment it puts the island and what stands on it back.

enum State { STANDS, SHAKES, FALLS, GONE }

const SHADER := preload("res://locations/air/islands/falling_island.gdshader")
const CELLS := preload("res://locations/air/islands/island_cells.gdshader")
const STEP := NelvarPixelArt.PIXEL
## The eye over the islands, world units; the sea (its parallax 0.6) is then 600 under them.
const HEIGHT := 900.0
## How deep it pales, dissolves, and is gone.
const PALES := Vector2(130.0, 640.0)
const MELTS := Vector2(430.0, 740.0)
const PULL := 430.0
## Down the screen for every unit it sinks: the eye looks a little aslant.
const SLANT := 0.1
const SHAKE_TIME := 0.9
const SHAKE_RATE := 30.0
## Its cracks open by this much a second at most.
const CRACK_RATE := 1.1
## Over the map's islands standing; falling, under them all, the later the higher.
const Z := -10

var id := -1
var art: NelvarIslandArt
var state := State.STANDS
## The cracks to come to (0..1), their light, and how near the Wanderer they come (world units).
var cracks := 0.0
var glow := 0.5
var spare := 0.0
## Its pieces (island_cells.gdshader), as large as its art; null if it is too far to be seen.
var cells: SubViewport

var _map: Node2D
var _view: NelvarWorldView
var _material: ShaderMaterial
var _cracked := 0.0
var _shaken := 0.0
var _shake_wait := 0.0
var _depth := 0.0
var _speed := 0.0
## What stands on it: [node, its transform, z_index, modulate, process_mode].
var _things: Array[Array] = []


## `sites`: NelvarIslandPieces.sites(), null for an island nobody can see.
func setup(on_map: Node2D, island: int, sites: Texture2D) -> void:
	_map = on_map
	id = island
	name = "Island%d" % id
	_view = on_map.get(&"world_view")
	art = _view.terrain_art[id]
	z_index = Z
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	material = _material
	if sites == null:
		return
	cells = SubViewport.new()
	cells.name = "Cells"
	cells.disable_3d = true
	cells.transparent_bg = true
	cells.size = Vector2i(art.surface_texture.get_size())
	cells.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(cells)
	var made := NelvarExpulsion.backdrop(cells, CELLS)
	made.set_shader_parameter(&"sites", sites)
	made.set_shader_parameter(&"size", Vector2(cells.size))
	made.set_shader_parameter(&"corner", corner())
	made.set_shader_parameter(&"cell_size", NelvarIslandPieces.CELL)
	_material.set_shader_parameter(&"cells", cells.get_texture())
	_material.set_shader_parameter(&"has_cells", true)


func _ready() -> void:
	_view.take(id, true)


func _exit_tree() -> void:
	put_back()
	if is_instance_valid(_view):
		_view.take(id, false)


func _draw() -> void:
	draw_texture_rect(art.underside_texture, art.world_rect, false)
	draw_texture_rect(art.surface_texture, art.world_rect, false)


## The world's art pixel in its art's corner.
func corner() -> Vector2:
	return (art.world_rect.position / STEP).round()


func is_standing() -> bool:
	return state == State.STANDS or state == State.SHAKES


## It begins to shake; after SHAKE_TIME it is ripe() to go.
func shake() -> void:
	state = State.SHAKES
	_shaken = 0.0
	_pick_up()


func ripe() -> bool:
	return state == State.SHAKES and _shaken >= SHAKE_TIME


## Someone stands on it: it holds on.
func calm() -> void:
	if state == State.SHAKES:
		state = State.STANDS
		put_back()
		position = Vector2.ZERO


## It goes down, the `turn`-th of them; nothing on it does anything any more.
func drop(turn: int) -> void:
	put_back()
	_pick_up()
	state = State.FALLS
	z_index = Z - 200 + turn * 2
	for thing in _things:
		var node: Node2D = thing[0]
		node.process_mode = Node.PROCESS_MODE_DISABLED
		node.z_index = z_index + 1 - (_view.z_index if node.get_parent() == _view else 0)
		if node is NelvarTree or node is NelvarProp:
			NelvarOcclusionOutline.remove_occluder(node)


## `real` seconds on, seen from over `eye`, the Wanderer at `feet`.
func advance(real: float, eye: Vector2, feet: Vector2) -> void:
	_cracked = move_toward(_cracked, cracks, CRACK_RATE * real)
	if cells != null:
		_material.set_shader_parameter(&"cracks", _cracked)
		_material.set_shader_parameter(&"glow", glow)
		_material.set_shader_parameter(&"spared", feet / STEP - corner())
		_material.set_shader_parameter(&"spare_reach", spare / STEP)
	match state:
		State.SHAKES:
			_shaken += real
			_shake_wait -= real
			if _shake_wait <= 0.0:
				_shake_wait = 1.0 / SHAKE_RATE
				var reach := 0.6 + 1.2 * minf(_shaken / SHAKE_TIME, 1.0)
				_move(Transform2D(0.0, Vector2(roundf(randf_range(-reach, reach)), roundf(randf_range(-reach, reach) * 0.6)) * STEP),
					Color.WHITE)
		State.FALLS:
			_speed += PULL * real
			_depth += _speed * real
			var melt := smoothstep(MELTS.x, MELTS.y, _depth)
			var fog := 0.85 * smoothstep(PALES.x, PALES.y, _depth)
			var near := HEIGHT / (HEIGHT + _depth)
			_material.set_shader_parameter(&"zoom", near)
			_material.set_shader_parameter(&"fog", fog)
			_material.set_shader_parameter(&"melt", melt)
			_move(Transform2D(0.0, Vector2(near, near), 0.0, eye * (1.0 - near) + Vector2(0.0, _depth * SLANT)),
				Color(1.0, 1.0, 1.0, 1.0 - melt).lerp(Color(0.86, 0.92, 1.0, 1.0 - melt), fog))
			if _depth >= MELTS.y:
				_go()


func _move(to: Transform2D, tint: Color) -> void:
	transform = to
	for thing in _things:
		if is_instance_valid(thing[0]):
			(thing[0] as Node2D).transform = to * (thing[1] as Transform2D)
			(thing[0] as Node2D).modulate = (thing[3] as Color) * tint


## In the clouds: neither it nor what stood on it is drawn.
func _go() -> void:
	state = State.GONE
	visible = false
	for thing in _things:
		if is_instance_valid(thing[0]):
			(thing[0] as Node2D).modulate = Color(1.0, 1.0, 1.0, 0.0)
	if cells != null:
		_material.set_shader_parameter(&"has_cells", false)
		cells.queue_free()
		cells = null


func _pick_up() -> void:
	for node: Node2D in _map.call(&"standing_on", id):
		_things.append([node, node.transform, node.z_index, node.modulate, node.process_mode])


## What stands on it is as it was.
func put_back() -> void:
	for thing in _things:
		if not is_instance_valid(thing[0]):
			continue
		var node: Node2D = thing[0]
		node.transform = thing[1]
		node.z_index = thing[2]
		node.modulate = thing[3]
		node.process_mode = thing[4]
		if state >= State.FALLS and node.is_inside_tree():
			hide_behind(node)
	_things.clear()


## A tree or a prop put back hides who stands behind it again.
static func hide_behind(node: Node2D) -> void:
	if node is NelvarTree:
		var tree := node as NelvarTree
		NelvarOcclusionOutline.add_occluder(tree, tree.art.texture,
			Rect2(tree.global_position + tree.art.local_rect.position, tree.art.local_rect.size))
	elif node is NelvarProp:
		var prop := node as NelvarProp
		NelvarOcclusionOutline.add_occluder(prop, prop.art.texture,
			Rect2(prop.global_position + prop.art.local_rect.position, prop.art.local_rect.size))
