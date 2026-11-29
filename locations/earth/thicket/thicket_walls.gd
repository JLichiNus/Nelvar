class_name NelvarThicketWalls
extends RefCounted
## The giant forest's walls as collision, built once onto the world layer: the ring's edge,
## the roots' walls (high on World, low on layer 6: the flight passes over) and the fallen
## giant's shell and root plate.

var root_bodies: Array[StaticBody2D] = []
var fallen_body: StaticBody2D


## Builds the walls onto `world_layer` (its bodies stay its children).
static func build(data: NelvarThicketData, world_layer: Node2D) -> NelvarThicketWalls:
	var walls := NelvarThicketWalls.new()
	var ring := StaticBody2D.new()
	ring.name = "GiantRing"
	ring.collision_layer = NelvarProp.WORLD_LAYER
	ring.collision_mask = 0
	var segments := PackedVector2Array()
	for i in data.boundary.size():
		segments.append(data.boundary[i])
		segments.append(data.boundary[(i + 1) % data.boundary.size()])
	var outline := ConcavePolygonShape2D.new()
	outline.segments = segments
	var collider := CollisionShape2D.new()
	collider.shape = outline
	ring.add_child(collider)
	world_layer.add_child(ring)
	for root in data.roots:
		for layer in [NelvarProp.WORLD_LAYER, NelvarProp.LOW_OBSTACLE_LAYER]:
			var body := _root_body(root, layer)
			if body != null:
				world_layer.add_child(body)
				walls.root_bodies.append(body)
	if data.fallen != null:
		walls.fallen_body = _fallen_body(data.fallen)
		world_layer.add_child(walls.fallen_body)
	return walls



static func _root_body(root: NelvarThicketData.Root, layer: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "Root_%d_%s" % [root.id, "high" if layer == NelvarProp.WORLD_LAYER else "low"]
	body.collision_layer = layer
	body.collision_mask = 0
	for i in root.points.size() - 1:
		if NelvarThicketData.segment_layer(root, i) != layer:
			continue
		# A box along the segment (flat ends: an arch or a trail starts right there), a
		# disc at each joint with the next box of the same wall.
		var a := root.points[i]
		var b := root.points[i + 1]
		var side := a.direction_to(b).orthogonal()
		var box := ConvexPolygonShape2D.new()
		box.points = PackedVector2Array([a + side * root.widths[i] * 0.5, b + side * root.widths[i + 1] * 0.5,
			b - side * root.widths[i + 1] * 0.5, a - side * root.widths[i] * 0.5])
		var shape := CollisionShape2D.new()
		shape.shape = box
		body.add_child(shape)
		if i + 2 < root.points.size() and NelvarThicketData.segment_layer(root, i + 1) == layer:
			var joint := CircleShape2D.new()
			joint.radius = root.widths[i + 1] * 0.5
			var disc := CollisionShape2D.new()
			disc.shape = joint
			disc.position = b
			body.add_child(disc)
	if body.get_child_count() == 0:
		body.free()
		return null
	return body


## The fallen giant's walls: the north and south shell (breaches in the south one), the
## closed end at the root plate, and the plate itself.
static func _fallen_body(fallen: NelvarThicketData.Fallen) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "FallenGiant"
	body.collision_layer = NelvarProp.WORLD_LAYER
	body.collision_mask = 0
	var axis := fallen.axis()
	var normal := fallen.normal()
	var length := fallen.length()
	var box := func(from: float, to: float, near: float, far: float) -> void:
		var shape := ConvexPolygonShape2D.new()
		shape.points = PackedVector2Array([fallen.start + axis * from + normal * near, fallen.start + axis * to + normal * near,
			fallen.start + axis * to + normal * far, fallen.start + axis * from + normal * far])
		var collider := CollisionShape2D.new()
		collider.shape = shape
		body.add_child(collider)
	box.call(0.0, length, -fallen.radius, -fallen.tunnel)
	var cuts: Array[Vector2] = []
	for breach in fallen.breaches:
		cuts.append(Vector2(breach.x - breach.y * 0.5, breach.x + breach.y * 0.5))
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var from := 0.0
	for cut in cuts:
		box.call(from, cut.x, fallen.tunnel, fallen.radius)
		from = cut.y
	box.call(from, length, fallen.tunnel, fallen.radius)
	box.call(0.0, fallen.plate_depth, -fallen.tunnel, fallen.tunnel)
	var plate := PackedVector2Array()
	for i in 20:
		var angle := TAU * i / 20.0
		plate.append(fallen.plate_center + axis * cos(angle) * fallen.plate_depth + normal * sin(angle) * fallen.plate_half)
	var shape := ConvexPolygonShape2D.new()
	shape.points = plate
	var collider := CollisionShape2D.new()
	collider.shape = shape
	body.add_child(collider)
	return body


## F3: the fallen giant's walls.
func draw_outlines(on: NelvarDebugOutlines) -> void:
	if fallen_body != null:
		for child in fallen_body.get_children():
			var shape := (child as CollisionShape2D).shape as ConvexPolygonShape2D
			on.draw_loop(shape.points, Color.MAGENTA, 2.0)
