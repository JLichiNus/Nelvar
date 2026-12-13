class_name NelvarMutation
extends Resource
## One mutation: always a gain and a cost at the same time (VISION §3).
##
## A mutation can be taken again up to max_stage times: every next stage
## deepens it, multiplying both its gains and its costs (stage II doubles
## them). Rule-changing mutations usually have a single stage.

## The four linked versions of a Wanderer (LORE §4). Who picked a mutation is
## one of them or SPONTANEOUS.
enum Version { AIR, EARTH, FIRE, ICE }
## How deep the mutation reaches: plain trade of stats, a change of how an
## ability works, or a change of the rules the player is used to.
enum Layer { STATS, ABILITY, RULE }

const SPONTANEOUS := -1
const VERSION_NAMES := ["Воздух", "Земля", "Огонь", "Лёд"]
## The versions' realities: their accents colour them (version_color()).
const VERSION_REALITIES := ["res://core/realities/air.tres", "res://core/realities/earth.tres",
	"res://core/realities/fire.tres", "res://core/realities/ice.tres"]
const SPONTANEOUS_NAME := "Спонтанная"
const SPONTANEOUS_COLOR := Color(0.78, 0.66, 1.0)
const STAGE_NAMES := ["I", "II", "III", "IV"]
## How much each version values every stat when it picks a mutation for all
## four of them (LORE §4.3). Air wants speed and flight, Earth wants to endure, Fire
## wants to hit hard, Ice wants control and short cooldowns. Unlisted stats count
## DEFAULT_WEIGHT.
const VERSION_WEIGHTS := [
	{  # Air
		&"move_speed": 1.4, &"acceleration": 1.0, &"flight_duration": 1.2,
		&"flight_cooldown": 1.2, &"flight_speed": 1.2, &"flight_unprotected": 0.6,
		&"primary_cooldown": 0.8, &"projectile_speed": 0.8, &"air_damage": 1.2,
		&"max_health": 0.4, &"damage_taken": 0.4, &"still_armor": 0.1,
		&"moving_vulnerability": 0.2, &"dash_distance": 1.2, &"dash_cooldown": 1.0,
		&"swipe_cooldown": 0.8, &"burnout_delay": 0.4,
		&"hammer_cooldown": 0.8,
		&"slide_distance": 1.2, &"slide_cooldown": 1.0, &"slash_cooldown": 0.8,
	},
	{  # Earth
		&"max_health": 1.5, &"damage_taken": 1.5, &"still_armor": 1.4, &"regen": 1.2,
		&"invulnerability": 1.0, &"kill_heal": 0.8, &"move_speed": 0.1,
		&"acceleration": 0.1, &"flight_duration": 0.1, &"flight_cooldown": 0.1,
		&"flight_speed": 0.1, &"moving_vulnerability": 0.2, &"flight_unprotected": 0.1,
		&"soul_heal": 1.3, &"souls_lost": 1.0, &"burnout_delay": 1.0, &"dash_distance": 0.1,
		&"roots_length": 1.0, &"slide_distance": 0.1,
	},
	{  # Fire
		&"damage": 1.6, &"primary_damage": 1.3, &"wave_damage": 1.3,
		&"compression_damage": 1.3, &"primary_cooldown": 1.0, &"primary_projectiles": 1.2,
		&"low_health_damage": 1.4, &"kill_heal": 1.0, &"air_damage": 0.8,
		&"ground_damage": 0.8, &"max_health": 0.2, &"damage_taken": 0.2,
		&"invulnerability": 0.2, &"swipe_damage": 1.3, &"brand_damage": 1.3,
		&"dash_damage": 1.0, &"trail_damage": 1.2, &"ray_damage": 1.3, &"exodus_rays": 1.2,
		&"soul_power": 1.5, &"souls_lost": 0.2, &"burnout_delay": 0.2,
		&"hammer_damage": 1.3, &"spikes_damage": 1.3, &"roots_damage": 1.2,
		&"slash_damage": 1.3, &"spin_damage": 1.3, &"shatter_damage": 1.4,
	},
	{  # Ice
		&"wave_cooldown": 1.4, &"compression_cooldown": 1.4, &"flight_cooldown": 0.8,
		&"compression_range": 1.2, &"wave_size": 1.1, &"wave_range": 1.0,
		&"invulnerability": 1.0, &"projectile_pierce": 1.0, &"primary_spread": 0.8,
		&"damage": 0.4, &"low_health_damage": 0.2, &"low_health_speed": 0.2,
		&"brand_cooldown": 1.4, &"exodus_cooldown": 1.4, &"dash_cooldown": 0.8,
		&"swipe_cooldown": 1.0, &"brand_range": 1.2, &"brand_damage": 0.4, &"ray_damage": 0.4,
		&"spikes_cooldown": 1.4, &"roots_cooldown": 1.4, &"palisade_cooldown": 1.4, &"hammer_cooldown": 1.0,
		&"spikes_length": 1.2, &"roots_length": 1.2, &"palisade_radius": 1.2, &"hammer_reach": 1.1,
		&"hammer_damage": 0.4, &"spikes_damage": 0.4, &"roots_damage": 0.4,
		&"slash_cooldown": 1.0, &"spin_cooldown": 1.4, &"slide_cooldown": 1.2, &"tomb_cooldown": 1.4,
		&"slash_reach": 1.1, &"spin_radius": 1.2, &"tomb_range": 1.2, &"slide_distance": 0.8,
		&"chill_power": 1.4, &"freeze_time": 1.4, &"slash_damage": 0.4, &"spin_damage": 0.4,
		&"shatter_damage": 0.4,
	},
]
const DEFAULT_WEIGHT := 0.35
## Chance to be offered of a colorless mutation (a rule has 0.45).
const COLORLESS_WEIGHT := 0.3

@export var id: StringName
@export var title: String
@export var layer: Layer = Layer.STATS
@export_range(1, 4) var max_stage: int = 2
## Modifiers at stage I (see NelvarStats). Stage N multiplies every value by N,
## except modifiers marked "fixed": true (on/off stats).
@export var modifiers: Array[Dictionary] = []
## Extra lines for what the stats cannot say themselves, at stage I. "{x}" in
## a line becomes "x" times the stage, so "{30}%" reads "30%" at I, "60%" at II.
@export var gain_lines: PackedStringArray = []
@export var cost_lines: PackedStringArray = []
## Relative chance to be offered or to appear spontaneously.
@export var weight: float = 1.0
## One short sentence: the gain and the cost in plain words, for the hover
## hint over the received mutations ("Ты быстрее, но хрупче.").
@export_multiline var summary: String = ""
## No element favours it (GDD §3.5, «Бесцветные»): the other versions never pick it — it
## comes only as one of the player's cards or spontaneously — and its card names no
## version it suits.
@export var colorless: bool = false


static func create(mutation_id: StringName, mutation_title: String, mutation_layer: Layer,
		stage_one: Array[Dictionary], gains: PackedStringArray = [],
		costs: PackedStringArray = [], stages: int = 2) -> NelvarMutation:
	var mutation := NelvarMutation.new()
	mutation.id = mutation_id
	mutation.title = mutation_title
	mutation.layer = mutation_layer
	mutation.modifiers = stage_one
	mutation.gain_lines = gains
	mutation.cost_lines = costs
	mutation.max_stage = stages
	mutation.weight = [1.0, 0.7, 0.45][mutation_layer]
	return mutation


## Sets the summary; returns self so the catalog can chain it.
func described(text: String) -> NelvarMutation:
	summary = text
	return self


## Makes it colorless (rarer than a rule); returns self so the catalog can chain it.
func without_color() -> NelvarMutation:
	colorless = true
	weight = COLORLESS_WEIGHT
	return self


func modifiers_at(stage: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for modifier in modifiers:
		var scaled := modifier.duplicate()
		if not modifier.get("fixed", false):
			for key in ["percent", "flat"]:
				if scaled.has(key):
					scaled[key] = float(scaled[key]) * stage
		result.append(scaled)
	return result


## {"gains": PackedStringArray, "costs": PackedStringArray} — short lines for
## the card: what the player gets (green) and what they pay (red).
func describe(stage: int) -> Dictionary:
	var gains := PackedStringArray()
	var costs := PackedStringArray()
	for modifier in modifiers_at(stage):
		var line := NelvarStats.describe_modifier(modifier)
		if line.is_empty():
			continue
		if NelvarStats.goodness(modifier) >= 0:
			gains.append(line)
		else:
			costs.append(line)
	for line in gain_lines:
		gains.append(_format_line(line, stage))
	for line in cost_lines:
		costs.append(_format_line(line, stage))
	return {"gains": gains, "costs": costs}


## How much `version` wants this mutation at `stage`: its gains weighed by
## what the version values minus its costs weighed the same way.
func score_for(version: int, stage: int) -> float:
	var weights: Dictionary = VERSION_WEIGHTS[version]
	var total := 0.0
	for modifier in modifiers_at(stage):
		var stat_weight := float(weights.get(modifier["stat"], DEFAULT_WEIGHT))
		total += NelvarStats.goodness(modifier) * NelvarStats.magnitude(modifier) * stat_weight
	return total


## The version that would want this mutation most (shown on its card).
func favored_version(stage: int = 1) -> int:
	var best := 0
	var best_score := -INF
	for version in Version.size():
		var score := score_for(version, stage)
		if score > best_score:
			best_score = score
			best = version
	return best


static func version_name(owner: int) -> String:
	return SPONTANEOUS_NAME if owner == SPONTANEOUS else VERSION_NAMES[owner]


static func version_color(owner: int) -> Color:
	if owner == SPONTANEOUS:
		return SPONTANEOUS_COLOR
	if _accents.is_empty():
		for path: String in VERSION_REALITIES:
			_accents.append((load(path) as NelvarMenuElement).accent)
	return _accents[owner]


static func stage_name(stage: int) -> String:
	return STAGE_NAMES[clampi(stage - 1, 0, STAGE_NAMES.size() - 1)]


## "{0.5}" in a description: an amount per stage. Compiled once for all mutations.
static var _amount_pattern := RegEx.create_from_string("\\{([0-9.]+)\\}")
## The versions' accents, read from their realities on first use (version_color()).
static var _accents := PackedColorArray()


func _format_line(line: String, stage: int) -> String:
	var result := line
	for found in _amount_pattern.search_all(line):
		var amount := float(found.get_string(1)) * stage
		result = result.replace(found.get_string(), ("%.1f" % amount).trim_suffix(".0"))
	return result
