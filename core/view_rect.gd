class_name NelvarViewRect
extends RefCounted
## The world on screen: what a viewport's camera shows, in world units.


## The world `viewport` shows, with `margin` round it.
static func of(viewport: Viewport, margin := 0.0) -> Rect2:
	var to_world := viewport.get_canvas_transform().affine_inverse()
	return Rect2(to_world * Vector2.ZERO, to_world.basis_xform(viewport.get_visible_rect().size)).grow(margin)
