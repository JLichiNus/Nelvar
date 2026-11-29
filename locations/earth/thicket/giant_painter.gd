class_name NelvarGiantPainter
extends RefCounted
## Paints the giants of the forest in the style of the earth's art (NelvarGiantArt): lit
## from the upper right, Bayer-dithered palettes on the world's art pixel grid, dark outlines
## on the shaded edges. A trunk is a wall wider than the screen: its foot with the flare and
## the solid bark going up out of the top of the screen, its top fading out smoothly
## (NelvarTrunkPainter). The roots (NelvarRootPainter), the fallen giant and its root plate
## (NelvarFallenPainter) lie along the ground and are cut into pieces that each sort by their
## own lowest point.
##
## The one door to those painters for the map. A big thing is painted with more pixels,
## never stretched. Stateless: one painter paints from many worker threads at once.

const Plan = NelvarGiantArt.Plan
const TrunkPlan = NelvarTrunkPainter.TrunkPlan
const FallenPlan = NelvarFallenPainter.FallenPlan
const PlatePlan = NelvarFallenPainter.PlatePlan
const Piece = NelvarGiantSheet.Piece
const Sheet = preload("res://locations/earth/thicket/giant_sheet.gd")
const FADES := NelvarGiantArt.FADES
const TOP_FADE := NelvarTrunkPainter.TOP_FADE

var _trunks := NelvarTrunkPainter.new()
var _roots := NelvarRootPainter.new()
var _fallen := NelvarFallenPainter.new()


## How high above its centre a trunk is painted (world units).
static func trunk_top(giant: NelvarThicketData.Giant) -> float:
	return NelvarTrunkPainter.trunk_top(giant)


# --- Trunks: in one go, or planned, painted in bands on any threads, then finished --------

func paint_trunk(giant: NelvarThicketData.Giant) -> NelvarSpriteArt:
	return _trunks.paint_trunk(giant)


func plan_trunk(giant: NelvarThicketData.Giant) -> TrunkPlan:
	return _trunks.plan_trunk(giant)


func paint_trunk_rows(plan: TrunkPlan, rows: Vector2i) -> Sheet:
	return _trunks.paint_trunk_rows(plan, rows)


func finish_trunk(plan: TrunkPlan, bands: Array) -> NelvarSpriteArt:
	return _trunks.finish_trunk(plan, bands)


# --- Roots ----------------------------------------------------------------------------------

func paint_root(root: NelvarThicketData.Root, species: int) -> Array[Piece]:
	return _roots.paint_root(root, species)


# --- The fallen giant and its root plate --------------------------------------------------

func paint_fallen(fallen: NelvarThicketData.Fallen) -> Array[Piece]:
	return _fallen.paint_fallen(fallen)


func plan_fallen(fallen: NelvarThicketData.Fallen) -> FallenPlan:
	return _fallen.plan_fallen(fallen)


func paint_fallen_rows(plan: FallenPlan, rows: Vector2i) -> Sheet:
	return _fallen.paint_fallen_rows(plan, rows)


func finish_fallen(plan: FallenPlan, bands: Array) -> Array[Piece]:
	return _fallen.finish_fallen(plan, bands)


func paint_plate(fallen: NelvarThicketData.Fallen) -> Piece:
	return _fallen.paint_plate(fallen)


func plan_plate(fallen: NelvarThicketData.Fallen) -> PlatePlan:
	return _fallen.plan_plate(fallen)


func paint_plate_columns(plan: PlatePlan, columns: Vector2i) -> Array:
	return _fallen.paint_plate_columns(plan, columns)


func finish_plate(plan: PlatePlan, bands: Array) -> Piece:
	return _fallen.finish_plate(plan, bands)
