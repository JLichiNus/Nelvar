class_name NelvarThicketWalls
extends RefCounted
## The giant forest's walls as collision, built once onto the world layer: the ring's edge
## and the fallen giant's shell and root plate.

var fallen_body: StaticBody2D


## Builds the walls onto `world_layer` (its bodies stay its children).
static func build(data: NelvarThicketData, world_layer: Node2D) -> NelvarThicketWalls:
	var walls := NelvarThicketWalls.new()
	var ring := StaticBody2D.new()
	ring.name = "GiantRing"
	ring.collision_layer = NelvarObstacle.WORLD_LAYER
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
	if data.fallen != null:
		walls.fallen_body = _fallen_body(data.fallen)
		world_layer.add_child(walls.fallen_body)
	return walls


## The fallen giant's walls: the north and south shell (breaches in the south one), the
## closed end at the root plate, and the plate itself.
static func _fallen_body(fallen: NelvarThicketData.Fallen) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.name = "FallenGiant"
	body.collision_layer = NelvarObstacle.WORLD_LAYER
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
