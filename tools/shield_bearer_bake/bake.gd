extends SceneTree
## Bakes the Shield Bearer's ink maps (golem.gd) into the PNGs NelvarShieldBearerArt reads:
## body.png, a CANVAS cell per direction (columns) and Pose (rows); shield.png, a cell per
## direction and crack stage. Re-run after changing golem.gd, then import:
##   godot --headless --path . --script tools/shield_bearer_bake/bake.gd
##   godot --headless --path . --import

const GOLEM := preload("res://tools/shield_bearer_bake/golem.gd")
const OUT := "res://enemies/shield_bearer/art/"
## How far a foot lifts on a step (texels).
const STEP := 1.5
## Per NelvarShieldBearer.Pose: [lift (+ right foot, - left), stride (+ right foot ahead,
## - left), breath in, bare]. The walk runs WALK_0..WALK_3: right foot through, down
## ahead, left foot through, down ahead.
const POSES := {
	NelvarShieldBearer.Pose.STAND: [0.0, 0.0, 0.0, false],
	NelvarShieldBearer.Pose.BREATH: [0.0, 0.0, 1.0, false],
	NelvarShieldBearer.Pose.WALK_0: [STEP, 0.0, 0.0, false],
	NelvarShieldBearer.Pose.WALK_1: [0.0, 1.0, 0.0, false],
	NelvarShieldBearer.Pose.WALK_2: [-STEP, 0.0, 0.0, false],
	NelvarShieldBearer.Pose.WALK_3: [0.0, -1.0, 0.0, false],
	NelvarShieldBearer.Pose.BARE: [0.0, 0.0, 0.0, true],
	NelvarShieldBearer.Pose.BARE_BREATH: [0.0, 0.0, 1.0, true],
	NelvarShieldBearer.Pose.BARE_WALK_0: [STEP, 0.0, 0.0, true],
	NelvarShieldBearer.Pose.BARE_WALK_1: [0.0, 1.0, 0.0, true],
	NelvarShieldBearer.Pose.BARE_WALK_2: [-STEP, 0.0, 0.0, true],
	NelvarShieldBearer.Pose.BARE_WALK_3: [0.0, -1.0, 0.0, true],
}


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
			var p: Array = POSES[pose]
			var map: Image = golem.body_map(angle, p[0], p[1], p[2], p[3])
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
