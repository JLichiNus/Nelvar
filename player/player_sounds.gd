class_name NelvarPlayerSounds
extends Node
## The player's sounds (player.tscn, node Sounds, the audio players under it):
## the shot wind that LMB keeps up, the wave's gust and the flight's lift,
## rush of air and landing. The player calls update() from its own _process.

## The shot wind holds its strength this long past the time the next shot is
## due, so a held LMB never lets it dip between shots...
const SHOT_WIND_HOLD_SLACK := 0.05
## ...and never shorter than this, so even a single shot lets the wind swell
## to (almost) its full volume: a tap sounds as loud as a held burst.
const SHOT_WIND_MIN_HOLD := 0.25
## Below this level (about -46 dB under full) the shot wind is cut off.
const SHOT_WIND_SILENT := 0.005
## Time constants (s) of the flight rush easing in after take-off and out on
## landing.
const FLIGHT_AIR_RISE := 0.15
const FLIGHT_AIR_RELEASE := 0.12

## LMB has no sound per shot: every shot keeps up a wind that dies down
## without them, so a tap is a short breath of wind and held LMB one steady
## wind (five separate sounds a second would wear the ear out). Every shot
## brings it to the same volume — firing faster only makes it last:
@export var shot_wind_volume_db: float = -24.0
## Seconds for the wind to die down without shots.
@export var shot_wind_fade: float = 0.12
## Time constants (s) of the heard level easing towards the strength: it
## swells in and drifts away instead of switching on and off.
@export var shot_wind_rise: float = 0.12
@export var shot_wind_release: float = 0.1
## Flight (Shift): the air rushing past while airborne. Volume at full speed;
## hovering in place it is this much quieter (dB).
@export var flight_air_volume_db: float = -29.0
@export var flight_air_still_db: float = 8.0

# Shot wind: strength the shots give (0..1), the heard level that follows it
# and how long the strength holds before it starts to die down.
var _wind_strength := 0.0
var _wind_level := 0.0
var _wind_hold := 0.0
# Loudness of the flight rush, 0..1 (eased, see _update_flight_air).
var _flight_air_level := 0.0

## LMB: a looped wind (tools/gen_sfx.py) that the shots feed.
@onready var shot_wind: AudioStreamPlayer = $ShotWind
## RMB: one gust that rushes ahead with the wave (wind_wave.tres: three
## variants, pitch nudged at random).
@onready var wave_sound: AudioStreamPlayer = $WaveSound
## Flight: a gust on take-off, a looped rush of air while airborne (louder
## the faster the player flies) and a soft settle on landing.
@onready var lift_sound: AudioStreamPlayer = $LiftSound
@onready var flight_air: AudioStreamPlayer = $FlightAir
@onready var land_sound: AudioStreamPlayer = $LandSound
@onready var _player := get_parent() as NelvarPlayer


func update(delta: float) -> void:
	_update_shot_wind(delta)
	_update_flight_air(delta)


# A shot brings the wind to full strength — never more, however often it
# fires — and holds it until the next shot is due, so held LMB is an even
# wind rather than one pulsing five times a second.
func feed_shot_wind() -> void:
	_wind_strength = 1.0
	_wind_hold = maxf(_player.stats.value(&"primary_cooldown") + SHOT_WIND_HOLD_SLACK, SHOT_WIND_MIN_HOLD)


# The heard level eases towards the strength the shots gave (exponentially,
# so it has no corners): it swells in, and once no shot keeps the strength
# up, it drifts away. A stronger wind is also a touch higher, like air
# speeding up. Silent wind is stopped.
func _update_shot_wind(delta: float) -> void:
	if _player.is_dead() or _player.is_falling():
		_wind_strength = 0.0
	_wind_hold -= delta
	if _wind_hold <= 0.0:
		_wind_strength = maxf(_wind_strength - delta / shot_wind_fade, 0.0)
	var ease_time := shot_wind_rise if _wind_strength > _wind_level else shot_wind_release
	_wind_level = lerpf(_wind_level, _wind_strength, 1.0 - exp(-delta / ease_time))
	if _wind_strength <= 0.0 and _wind_level < SHOT_WIND_SILENT:
		_wind_level = 0.0
		if shot_wind.playing:
			shot_wind.stop()
		return
	if not shot_wind.playing:
		# A random point of the loop, so puffs do not all sound alike.
		shot_wind.play(randf() * shot_wind.stream.get_length())
	shot_wind.volume_db = shot_wind_volume_db + linear_to_db(_wind_level)
	shot_wind.pitch_scale = lerpf(0.96, 1.04, _wind_level)


# The flight rush eases in after take-off, follows the flying speed (quiet
# when hovering, louder and a touch higher at full speed) and eases out on
# landing or death. Silent, it is stopped.
func _update_flight_air(delta: float) -> void:
	var target := 0.0
	if _player.is_airborne() and not _player.is_dead() and not _player.is_falling():
		var stats := _player.stats
		var top_speed := stats.value(&"move_speed") * stats.value(&"flight_speed") * _player.run_speed_multiplier
		var speed := clampf(_player.velocity.length() / maxf(top_speed, 1.0), 0.0, 1.0)
		target = db_to_linear(-flight_air_still_db * (1.0 - speed))
	var ease_time := FLIGHT_AIR_RISE if target > _flight_air_level else FLIGHT_AIR_RELEASE
	_flight_air_level = lerpf(_flight_air_level, target, 1.0 - exp(-delta / ease_time))
	if target <= 0.0 and _flight_air_level < SHOT_WIND_SILENT:
		_flight_air_level = 0.0
		if flight_air.playing:
			flight_air.stop()
		return
	if not flight_air.playing:
		flight_air.play(randf() * flight_air.stream.get_length())
	flight_air.volume_db = flight_air_volume_db + linear_to_db(_flight_air_level)
	flight_air.pitch_scale = lerpf(0.95, 1.05, _flight_air_level)
