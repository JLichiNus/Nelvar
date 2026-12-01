class_name NelvarPixelBurst
extends RefCounted
## A one-shot burst of square art pixels thrown up from a point that fall back: dust,
## spores, splashes. The particles free themselves when done.


static func spawn(parent: Node, point: Vector2, color: Color, count: int, speed := Vector2(50.0, 140.0),
		lifetime := 0.6, spread := 70.0, gravity := 320.0) -> void:
	var particles := CPUParticles2D.new()
	particles.one_shot = true
	particles.explosiveness = 0.9
	particles.amount = count
	particles.lifetime = lifetime
	particles.direction = Vector2.UP
	particles.spread = spread
	particles.initial_velocity_min = speed.x
	particles.initial_velocity_max = speed.y
	particles.gravity = Vector2(0.0, gravity)
	particles.scale_amount_min = NelvarPixelArt.PIXEL
	particles.scale_amount_max = NelvarPixelArt.PIXEL
	particles.color = color
	particles.position = point
	particles.z_index = 20
	particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	particles.finished.connect(particles.queue_free)
	parent.add_child(particles)
	particles.emitting = true
