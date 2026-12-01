@abstract
class_name NelvarThing
extends StaticBody2D
## Anything standing on an earth, fire or ice map (NelvarEarthThing, NelvarFireThing,
## NelvarIceThing). The origin is the ground point: it drives Y-sorting against the player
## and centres the collider. The art may come later (set_art): the collision stands from
## the start. Plants lean in the wind in whole art pixels (NelvarSway calls set_gust); a
## statue opens its eye while the player is near and watches them (a kit that has statues
## calls _watch() from its _process: a script with _process is processed from ready on).

const STEP := NelvarPixelArt.PIXEL
## Statues: the eye opens within this distance and closes beyond the next.
const EYE_OPEN_DISTANCE := 260.0
const EYE_CLOSE_DISTANCE := 320.0

## The map's Thing (each kit has its own class): position, radius, solid, footprint().
var thing
var art: NelvarSpriteArt
var show_collision := false
## Current lean of a plant's top, art pixels.
var lean := 0
## Statues: whose approach opens the eye.
var watcher: Node2D

## 0 closed, 1 a slit, 2 open.
var _eye := 0
var _look := 0
var _eye_timer := 0.0


## The kit's Kind names, for the node's name.
@abstract func _kind_names() -> Array


## Rocks and the like stand on the rock layer of their size (NelvarObstacle.rock_layer).
@abstract func _is_rock() -> bool


## Trees collide (and show in F3) as a circle of their radius, the rest as the footprint.
func _is_round() -> bool:
	return false


## The eye's outline, white and pupil (kits with statues).
func _eye_colors() -> PackedColorArray:
	return PackedColorArray()


## Low things on the ground never hide the player.
func occludes() -> bool:
	return true


## Marks over the art and under the eye (the ice's glints).
func _draw_marks() -> void:
	pass


func setup(spec, artwork: NelvarSpriteArt = null) -> void:
	thing = spec
	name = "%s_%d" % [(_kind_names()[spec.kind] as String).capitalize().replace(" ", ""), spec.id]
	position = spec.position
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	collision_layer = 0
	collision_mask = 0
	if artwork != null:
		set_art(artwork)
	if not spec.solid:
		return
	collision_layer = NelvarObstacle.rock_layer(spec.radius) if _is_rock() else NelvarObstacle.WORLD_LAYER
	collision_mask = 2
	var collider := CollisionShape2D.new()
	collider.name = "Collision"
	if _is_round():
		var circle := CircleShape2D.new()
		circle.radius = spec.radius
		collider.shape = circle
	else:
		var shape := ConvexPolygonShape2D.new()
		shape.points = NelvarObstacle.footprint_polygon(spec.footprint())
		collider.shape = shape
	add_child(collider)


## The art painted after the node went up.
func set_art(artwork: NelvarSpriteArt) -> void:
	art = artwork
	if is_inside_tree():
		_add_occluder()
	queue_redraw()


func _enter_tree() -> void:
	_add_occluder()


func _add_occluder() -> void:
	if art != null and art.texture != null and occludes():
		NelvarOcclusionOutline.add_occluder(self, art.texture,
			Rect2(global_position + art.local_rect.position, art.local_rect.size))


func _exit_tree() -> void:
	NelvarOcclusionOutline.remove_occluder(self)


## Called with the wind's strength here (the map's NelvarSway); redraws on a change.
func set_gust(value: float) -> void:
	var amount := art.sway
	var next := 0
	if value > 0.8:
		next = amount
	elif value > 0.45 or (amount > 1 and value > 0.3):
		next = 1
	elif value < -0.85:
		next = -1
	if next != lean:
		lean = next
		queue_redraw()


## Statues: opens the eye (through the slit, one step at a time) while the watcher is
## near, and turns the pupil towards them.
func _watch(delta: float) -> void:
	if art == null or watcher == null or not is_instance_valid(watcher) or not art.eye.is_finite():
		return
	var distance := global_position.distance_to(watcher.global_position)
	var wanted := 2 if distance < EYE_OPEN_DISTANCE else (_eye if distance < EYE_CLOSE_DISTANCE else 0)
	var look := clampi(roundi((watcher.global_position.x - global_position.x - art.eye.x * STEP) / 90.0), -1, 1)
	_eye_timer -= delta
	if wanted != _eye and _eye_timer <= 0.0:
		_eye += signi(wanted - _eye)
		_eye_timer = 0.12
		queue_redraw()
	if look != _look:
		_look = look
		if _eye > 0:
			queue_redraw()


func _draw() -> void:
	if art == null or art.texture == null:
		return
	if lean == 0:
		draw_texture_rect(art.texture, art.local_rect, false)
	else:
		_draw_leaning()
	_draw_marks()
	if _eye > 0:
		_draw_eye()
	if show_collision and thing.solid:
		if _is_round():
			draw_circle(Vector2.ZERO, thing.radius, NelvarObstacle.DEBUG_COLOR, false, 2.0)
		else:
			var outline := NelvarObstacle.footprint_polygon(thing.footprint())
			outline.append(outline[0])
			draw_polyline(outline, NelvarObstacle.DEBUG_COLOR, 2.0)


## The top of the art leans by `lean`, the middle by half of it, the rest stands still.
func _draw_leaning() -> void:
	var rect := art.local_rect
	var rows := roundi(rect.size.y / STEP)
	var above := -rect.position.y / STEP
	var cuts: Array[int] = [0, clampi(int(above * 0.38), 0, rows), clampi(int(above * 0.7), 0, rows), rows]
	var shifts: Array[int] = [lean, int(lean / 2.0), 0]
	for i in 3:
		if cuts[i + 1] <= cuts[i]:
			continue
		var source := Rect2(0, cuts[i], rect.size.x / STEP, cuts[i + 1] - cuts[i])
		var target := Rect2(rect.position + Vector2(shifts[i], cuts[i]) * STEP,
			Vector2(rect.size.x, (cuts[i + 1] - cuts[i]) * STEP))
		draw_texture_rect_region(art.texture, target, source)


## The open eye over the baked lid: a pale slit, then a full eye; the pupil looks
## towards the watcher.
func _draw_eye() -> void:
	var colors := _eye_colors()
	var center := art.eye
	var half := 2
	var cell := Vector2.ONE * STEP
	for dx in range(-half + 1, half):
		draw_rect(Rect2((center + Vector2(dx, 0)) * STEP, cell), colors[1])
	if _eye == 2:
		for dx in range(-half + 1, half):
			draw_rect(Rect2((center + Vector2(dx, -1)) * STEP, cell), colors[0])
		draw_rect(Rect2((center + Vector2(-half, 0)) * STEP, cell), colors[0])
		draw_rect(Rect2((center + Vector2(half, 0)) * STEP, cell), colors[0])
	draw_rect(Rect2((center + Vector2(_look, 0)) * STEP, cell), colors[2])
