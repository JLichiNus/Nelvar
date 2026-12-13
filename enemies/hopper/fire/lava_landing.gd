class_name NelvarLavaLanding
extends NelvarHopperLanding
## The fire hopper's landing: it cracks the rock and a blot of lava comes out, like the
## volcano's splashes (it burns and slows, then sets into a safe crust). The crater makes
## it (NelvarGround.landing_host = its NelvarLavaSplashes): the blot's own warning is the
## mark, and the lava comes where it was warned. Without a crater (the test arena) the
## hopper only hops.


func _init() -> void:
	radius = 34.0
	max_active = 6
	group = &"hopper_lava"


func can_place(hopper: NelvarHopper) -> bool:
	var host := _host(hopper)
	return host != null and host.call("can_add_blot")


## The blot is already counted from the windup.
func can_land(_hopper: NelvarHopper) -> bool:
	return true


func mark(hopper: NelvarHopper, point: Vector2, lead: float) -> Node2D:
	var host := _host(hopper)
	if host == null:
		return null
	return host.call("add_blot", point, radius, lead, hopper)


## The crater brings the lava out on its own clock.
func land(_hopper: NelvarHopper, _point: Vector2) -> void:
	pass


func cancel(hopper: NelvarHopper, mark_node: Node2D) -> void:
	var host := _host(hopper)
	if host != null and is_instance_valid(mark_node):
		host.call("cancel_blot", mark_node)


func follows() -> bool:
	return false


func _host(hopper: NelvarHopper) -> Object:
	if hopper.ground == null or not is_instance_valid(hopper.ground.landing_host):
		return null
	return hopper.ground.landing_host
