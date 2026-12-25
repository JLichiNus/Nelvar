class_name NelvarViewRect
extends RefCounted
## The world on screen: what a viewport's camera shows, in world units.

## How much earlier than its edge a thing counts as seen (sees()), world units.
const VIEW_SPARE := 100.0


## The world `viewport` shows, with `margin` round it.
static func of(viewport: Viewport, margin := 0.0) -> Rect2:
	var to_world := viewport.get_canvas_transform().affine_inverse()
	return Rect2(to_world * Vector2.ZERO, to_world.basis_xform(viewport.get_visible_rect().size)).grow(margin)


## True when something reaching `reach` round `point` (world units) may be on the screen of
## `viewport`: what is drawn anew every frame need not be while this is false. A little
## early (VIEW_SPARE), for a camera that moves after it was asked.
static func sees(viewport: Viewport, point: Vector2, reach: float) -> bool:
	return of(viewport, reach + VIEW_SPARE).has_point(point)
