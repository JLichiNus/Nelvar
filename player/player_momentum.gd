class_name NelvarPlayerMomentum
extends Node
## Напор — пассивка Вихря (GDD §2.2.3; player.tscn, node Momentum): копится, пока он
## движется по земле, гаснет, когда он стоит или ползёт, и сбивается ударом. Ускоряет
## снаряды и шаг; Волна ветра забирает весь Напор и бьёт сильнее (release()).
##
## Живёт на игроке, а не в забеге: каждая локация начинается с нуля. Игрок зовёт
## update() из своего _use_abilities, поэтому мёртвый, падающий или удерживаемый сценой
## Вихрь Напор не копит и не теряет.

## Emitted when the value changes by a hit or a release (not by the steady build-up):
## the bar flashes on it. `amount` — how much was taken.
signal spent(amount: float, by_hit: bool)

const MAXIMUM := 100.0
## Per second while moving on the ground at least MOVING_SHARE of the walking speed.
const GAIN := 20.0
const MOVING_SHARE := 0.7
## Per second while slower than that on the ground.
const DECAY := 25.0
## Knocked out by every hit that hurts.
const HIT_LOSS := 40.0
## At full Напор: the shots come this much more often, the Wanderer moves this much faster.
const FIRE_RATE_BONUS := 0.4
const SPEED_BONUS := 0.2
## At full Напор the wave deals this many times more damage (1 = +100%) and grows this much.
const WAVE_DAMAGE_BONUS := 1.0
const WAVE_SIZE_BONUS := 0.5

var value := 0.0

@onready var _player := get_parent() as NelvarPlayer


func _ready() -> void:
	_player.damaged.connect(_on_damaged)


## 0..1.
func share() -> float:
	return value / MAXIMUM


func update(delta: float) -> void:
	# Полёт и бросок гейзера: Напор не копится и не гаснет.
	if _player.is_airborne():
		return
	var walk_speed := _player.stats.value(&"move_speed") * _player.move_scale * _player.ability_speed_scale
	if _player.velocity.length() >= walk_speed * MOVING_SHARE and walk_speed > 0.0:
		value = minf(value + GAIN * delta, MAXIMUM)
	else:
		value = maxf(value - DECAY * delta, 0.0)


## Multiplier of the shots' rate.
func fire_rate() -> float:
	return 1.0 + FIRE_RATE_BONUS * share()


## Multiplier of the movement speed.
func speed_multiplier() -> float:
	return 1.0 + SPEED_BONUS * share()


## The wave takes it all: returns the share (0..1) it took.
func release() -> float:
	var taken := share()
	if value > 0.0:
		spent.emit(value, false)
	value = 0.0
	return taken


## Console and tests.
func set_value(amount: float) -> void:
	value = clampf(amount, 0.0, MAXIMUM)


func _on_damaged(_amount: float, _from: Vector2) -> void:
	var lost := minf(HIT_LOSS, value)
	if lost <= 0.0:
		return
	value -= lost
	spent.emit(lost, true)
