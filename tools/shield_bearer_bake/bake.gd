extends SceneTree
## Bakes the Shield Bearer's ink maps (golem.gd) into the PNGs NelvarShieldBearerArt reads:
## body.png, a CANVAS cell per direction (columns) and Pose (rows); shield.png, a cell per
## direction and crack stage. Re-run after changing golem.gd, then import:
##   godot --headless --path . --script tools/shield_bearer_bake/bake.gd
##   godot --headless --path . --import

const GOLEM := preload("res://tools/shield_bearer_bake/golem.gd")
const OUT := "res://enemies/shield_bearer/art/"
## The step of WALK_1 (texels the foot lifts).
const STEP := 1.5


func _initialize() -> void:
	var golem := GOLEM.new()
	var cell := NelvarShieldBearer.CANVAS
	var directions := NelvarShieldBearer.SHIELD_DIRECTIONS
	var poses := NelvarShieldBearer.Pose.values()
	var started := Time.get_ticks_msec()
	var body := Image.create(cell.x * directions, cell.y * poses.size(), false, Image.FORMAT_RGBA8)
	for pose: int in poses:
		for index in directions:
			var angle := index * TAU / directions
			var lift := STEP if pose == NelvarShieldBearer.Pose.WALK_1 else 0.0
			var map: Image = golem.body_map(angle, lift, pose == NelvarShieldBearer.Pose.BARE)
			body.blit_rect(map, Rect2i(Vector2i.ZERO, cell), Vector2i(index * cell.x, pose * cell.y))
		printerr("body pose %d done" % pose)
	var shield := Image.create(cell.x * directions, cell.y * NelvarShieldBearerArt.STAGES, false, Image.FORMAT_RGBA8)
	for stage in NelvarShieldBearerArt.STAGES:
		for index in directions:
			var map: Image = golem.shield_map(index * TAU / directions, stage)
			shield.blit_rect(map, Rect2i(Vector2i.ZERO, cell), Vector2i(index * cell.x, stage * cell.y))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	body.save_png(ProjectSettings.globalize_path(OUT + "body.png"))
	shield.save_png(ProjectSettings.globalize_path(OUT + "shield.png"))
	printerr("baked in %.1f s" % ((Time.get_ticks_msec() - started) / 1000.0))
	quit()
