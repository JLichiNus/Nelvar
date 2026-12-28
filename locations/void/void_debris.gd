class_name NelvarVoidDebris
extends Node2D
## One piece of the Void on screen: the underside hangs below every surface
## (z_index -1 inside the world node), the surface on top, an additive glow over it.
## NelvarVoidMain drives it with the shared Void clock, so what is drawn always
## matches what can be stood on.

const GLOW_MATERIAL_BLEND := CanvasItemMaterial.BLEND_MODE_ADD

var piece: NelvarVoidData.Debris
var art: NelvarDebrisPainter.Art
## Extra glow on top of the breathing (the arena flares up when the fight starts).
var glow_boost := 0.0

var _underside: Node2D
var _surface: Node2D
var _glow: Node2D
var _glow_phase := 0.0


func setup(data: NelvarVoidData.Debris, artwork: NelvarDebrisPainter.Art) -> void:
	piece = data
	name = "Debris_%d" % data.id if data.id >= 0 else "Monolith"
	_glow_phase = float(data.appearance_seed % 1000) / 1000.0 * TAU
	if artwork != null:
		set_art(artwork)
	sync(0.0)


## The artwork may arrive later (the monolith is painted on a worker thread); the
## piece already stands and can be walked on meanwhile.
func set_art(artwork: NelvarDebrisPainter.Art) -> void:
	art = artwork
	_underside = _layer(art.underside, -1, art.underside_meshes)
	_surface = _layer(art.surface, 0, art.surface_meshes)
	if art.glow != null:
		_glow = _layer(art.glow, 1, art.glow_meshes)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = GLOW_MATERIAL_BLEND
		_glow.material = mat


## One layer of the art: the whole texture, or only the parts of it in `meshes`.
func _layer(texture: Texture2D, z: int, meshes: Array[ArrayMesh]) -> Node2D:
	var layer: Node2D
	if meshes.is_empty():
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		layer = sprite
	else:
		layer = Node2D.new()
		for mesh in meshes:
			var part := MeshInstance2D.new()
			part.mesh = mesh
			part.texture = texture
			part.use_parent_material = true
			layer.add_child(part)
	layer.position = art.rect.position
	layer.scale = Vector2.ONE * NelvarDebrisPainter.PIXEL
	layer.z_index = z
	add_child(layer)
	return layer


## Whether this piece's surface hides everything below it all over `area` (world).
func covers(area: Rect2) -> bool:
	if art == null or not Rect2(position + art.rect.position, art.rect.size).encloses(area):
		return false
	var local := Rect2(area.position - position, area.size)
	var corners := PackedVector2Array([local.position, Vector2(local.end.x, local.position.y),
		local.end, Vector2(local.position.x, local.end.y)])
	return Geometry2D.clip_polygons(corners, piece.polygon).is_empty()


func sync(time: float) -> void:
	position = (piece.position + piece.offset_at(time)).round()
	if _glow != null:
		var breath := 0.55 + 0.3 * sin(time * 0.9 + _glow_phase)
		_glow.modulate.a = clampf(breath + glow_boost, 0.0, 1.0)
	if piece.motion != NelvarVoidData.Motion.FLICKER:
		return
	# Solid -> flickering warning -> almost gone (a faint ghost stays) -> back.
	var cycle := piece.cycle_at(time)
	var solid_time := NelvarVoidData.FLICKER_SOLID_SHARE * piece.period
	var now := cycle * piece.period
	var alpha := 1.0
	if now >= solid_time:
		var gone := (now - solid_time) / (piece.period - solid_time)
		# Fades back in during the last moment before it is solid again.
		alpha = 0.07 if gone < 0.85 else lerpf(0.07, 0.8, (gone - 0.85) / 0.15)
	elif now > solid_time - NelvarVoidData.FLICKER_WARN_TIME:
		alpha = 1.0 if int(now * 14.0) % 2 == 0 else 0.35
	modulate.a = alpha
