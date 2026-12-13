class_name NelvarSpiderThread
extends Area2D
## The thread a spider hangs on (NelvarSpider, a child of it): a narrow strip from the top
## of its body up toward the crown, on the Enemies layer while it hangs low, so the
## player's shot finds it. A shot cuts it (NelvarSpider.cut: the spider falls and is
## stunned); the thread takes no damage itself. The wave only turns aside off it
## (deflect): it hits the body on its own. Not in the "enemies" group: compression picks
## the spider, not its thread.

const LAYER_ENEMIES := 8

var spider: NelvarSpider
var _rect: RectangleShape2D
var _shape: CollisionShape2D
var _on := false


func setup(owner_spider: NelvarSpider, width: float, length: float) -> void:
	spider = owner_spider
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	_rect = RectangleShape2D.new()
	_rect.size = Vector2(width, length)
	_shape = CollisionShape2D.new()
	_shape.shape = _rect
	add_child(_shape)


## Each physics frame: on or off, and where the strip starts (the top of the body, local
## to the spider); it goes straight up from there.
func place(on: bool, top: Vector2) -> void:
	_shape.position = top + Vector2(0.0, -_rect.size.y * 0.5)
	if on == _on:
		return
	_on = on
	# Hits come from physics signals: layers only deferred.
	set_deferred("collision_layer", LAYER_ENEMIES if on else 0)
	set_deferred("monitorable", on)


func is_active() -> bool:
	return _on


## A shot (NelvarWindProjectile) cuts it.
func take_damage(_amount: float, _from: Vector2 = Vector2.INF) -> void:
	if _on and spider != null and is_instance_valid(spider):
		spider.cut()


## The wave and the Devourer's swipe pass it by (both call only this on what has it;
## the swipe adds its style, like on the Whistler's bubble).
func deflect(_direction: Vector2, _style := &"wind") -> void:
	pass
