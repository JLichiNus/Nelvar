class_name NelvarProp
extends StaticBody2D
## A rock or a bush on the islands. The origin is the ground centre of its footprint: it
## drives Y-sorting against the player, and for rocks also the elliptic collider. Bushes do
## not collide. A bush rustles (rustle()): its leaves sway a pixel to either side and a few
## fly out of it.

## How fast the leaves sway while it rustles (shifts a second).
const RUSTLE_RATE := 12.0

var prop_data: NelvarPropData.PropSpec
var art: NelvarPropArt
var show_collision := false
var _rustle_left := 0.0
var _sway := 0.0


func setup(data: NelvarPropData.PropSpec, artwork: NelvarPropArt) -> void:
	prop_data = data
	art = artwork
	name = "%s_%d" % ["Rock" if data.is_solid() else "Bush", data.id]
	position = data.position
	collision_layer = 0
	collision_mask = 0
	if not data.is_solid():
		return
	collision_layer = NelvarObstacle.rock_layer(data.radius)
	collision_mask = 2
	var shape := ConvexPolygonShape2D.new()
	shape.points = NelvarObstacle.footprint_polygon(data.footprint())
	var collider := CollisionShape2D.new()
	collider.name = "RockCollision"
	collider.shape = shape
	add_child(collider)


func _ready() -> void:
	set_process(false)


## Shaken (a Sky Jelly's tentacles sifting through it) for `time`: the leaves sway a pixel to
## either side, and 2–3 leaves fly out of it. A rock does not rustle.
func rustle(time: float = 0.6) -> void:
	if prop_data == null or prop_data.is_solid() or art == null:
		return
	_rustle_left = maxf(_rustle_left, time)
	set_process(true)
	var parent := get_parent()
	if parent != null:
		NelvarPixelBurst.spawn(parent, global_position + Vector2(0.0, -prop_data.radius * 0.8), _leaf_color(),
			randi_range(2, 3), Vector2(40.0, 110.0), 0.9, 80.0, 140.0)


func is_rustling() -> bool:
	return _rustle_left > 0.0


func _process(delta: float) -> void:
	_rustle_left -= delta
	var sway := 0.0
	if _rustle_left > 0.0 and art != null:
		sway = (1.0 if int(_rustle_left * RUSTLE_RATE) % 2 == 0 else -1.0) * art.pixel_size
	else:
		set_process(false)
	if sway != _sway:
		_sway = sway
		queue_redraw()


## The leaves' colour: the first painted pixel across the middle of the art.
func _leaf_color() -> Color:
	if art != null and art.image != null:
		var y := art.image.get_height() / 2
		for x in art.image.get_width():
			var c := art.image.get_pixel(x, y)
			if c.a > 0.5:
				return c
	return Color(0.42, 0.7, 0.36)


func _enter_tree() -> void:
	# Like tree crowns: whoever stands behind gets an outline drawn over the prop.
	if art != null:
		NelvarOcclusionOutline.add_occluder(self, art.texture,
			Rect2(global_position + art.local_rect.position, art.local_rect.size))


func _exit_tree() -> void:
	NelvarOcclusionOutline.remove_occluder(self)


func _draw() -> void:
	if art == null:
		return
	draw_texture_rect(art.texture, Rect2(art.local_rect.position + Vector2(_sway, 0.0), art.local_rect.size), false)
	if show_collision and prop_data.is_solid():
		var outline := NelvarObstacle.footprint_polygon(prop_data.footprint())
		outline.append(outline[0])
		draw_polyline(outline, NelvarObstacle.DEBUG_COLOR, 2.0)
