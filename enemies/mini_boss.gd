@abstract
class_name NelvarMiniBoss
extends NelvarEnemy
## A map's mini-boss (GDD §4.17): one a map, in a lair of its own, the map's main objective.
## What every mini-boss shares; a concrete one (NelvarRhinoBeetle) adds how it lives, moves
## and fights.
##
## - The map puts it in its lair when it is made (NelvarLocation.set_mini_boss()); the
##   spawner never brings one (head_count() 0). It does not come to the player: while it
##   is in its lair (fighting() false) it lives its own life, until the player comes within
##   notice_range in sight or hits it (begin_fight()).
## - The fight: the first time on the map a title and a call, then the bar at the top of the
##   screen (NelvarBossHud of the map's interface: one bar over all its health, a diamond per
##   phase). Further than bar_range from the player for bar_lost_time the bar goes, nearer
##   again it comes back; the boss does not heal and does not forget the player.
## - Its health grows with the map's number in the run (boss_health()); its attacks do not.
## - Phases: phase_shares[i] is the share of health phase i starts at; _enter_phase() is
##   called on each.
## - Its death: the reward (kill_share kills that do not grow the Rejection — the map gives
##   the Rejection its own share — and a mutation ripe at once), the title, defeated.
##
## The map's interface is found through the parents (a node with `ui`), untyped: a test
## compiled before the autoloads can then use this class.

## Its health changed (the bar): when it is hurt and when it appears.
signal health_changed(current: float, maximum: float)
signal phase_changed(phase: int)
## It died: the map lifts the Rejection's cap and marks the objective.
signal defeated
## Its fight began (the first time on the map, or after it was called back).
signal fight_started
## Its bar came up (true) or went (false): the map's spawner thins its crowd meanwhile.
signal bar_shown(shown: bool)

const DEFEAT_TITLE := "ПОВЕРЖЕН"

@export_category("Mini-boss")
## Its name on the bar, and in the objective ("Убить <objective_name>").
@export var display_name := ""
@export var objective_name := ""
## The title the first fight shows, and the line under it.
@export var title_text := ""
@export var subtitle_text := ""
## The line under the bar in each phase.
@export var phase_names: PackedStringArray = []
## The bar's colour in each phase.
@export var bar_colors: Array[Color] = []
## The colours of its bar's frame, name, diamonds and titles (its map's); null: the bar's own.
@export var hud_style: NelvarBossHudStyle
## Its health on the run's first map; every next map adds health_growth of it.
@export var base_health: float = 2000.0
@export var health_growth: float = 0.15
## The share of health each phase starts at, the first 1.0.
@export var phase_shares := PackedFloat32Array([1.0])
## The fight begins with the player this near and in sight.
@export var notice_range: float = 700.0
## The bar goes once the player has been further than this for bar_lost_time.
@export var bar_range: float = 1400.0
@export var bar_lost_time: float = 3.0
## The share of the spawner's crowd allowed while its bar is up.
@export var spawner_scale: float = 0.5
## Its call when the fight first begins (heard over the map).
@export var call_stream: AudioStream
## Compression holds it ever less: a hold within hold_memory of the last one's end lasts
## hold_fade of that one; after hold_stacks of them it is neither held nor broken off until
## hold_memory has passed (a mini-boss is not kept still all fight).
@export var hold_memory: float = 10.0
@export var hold_fade: float = 0.5
@export var hold_stacks: int = 3

## The phase it is in, from 0.
var phase := 0
## The map's boss bar, null where there is none (a test, an arena).
var hud: NelvarBossHud

var _fighting := false
## Its fight has begun once on this map (the title is shown once).
var _met := false
var _bar_up := false
var _far_time := 0.0
## Holds in a row (apply_hold) and when their memory ends, in seconds of physics time.
var _holds := 0
var _hold_memory_until := -INF


func _ready() -> void:
	max_health = boss_health()
	super()
	hud = _find_hud()
	health_changed.emit.call_deferred(health, max_health)


## Its art painted on a thread while it is still out of the tree, held back by a map made
## ahead (NelvarLocation.set_mini_boss()): nothing of it is left to paint when it comes.
func warm_art() -> void:
	pass


## warm_art() is at work still.
func is_warming() -> bool:
	return false


## The painting stops (a mini-boss that leaves, or was never let out).
func stop_warming() -> void:
	pass


## A held one dropped with its map never was in the tree: no _exit_tree stops its painting.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stop_warming()


## Its health on this map: base_health, health_growth more for every map before it.
func boss_health() -> float:
	return base_health * (1.0 + health_growth * (map_number() - 1))


## Not one of the spawner's: it never counts it nor brings one.
func head_count() -> int:
	return 0


## In its fight (out of its lair).
func fighting() -> bool:
	return _fighting


## Its bar is on screen: the player is in its fight (a Линька waits till it is over).
func bar_up() -> bool:
	return _bar_up and not is_dead()


## A living mini-boss's bar is on screen in `tree`.
static func any_bar_up(tree: SceneTree) -> bool:
	for node in tree.get_nodes_in_group(&"enemies"):
		var boss := node as NelvarMiniBoss
		if boss != null and boss.bar_up():
			return true
	return false


## The fight begins (the player came or hit it): the title the first time, the bar.
func begin_fight() -> void:
	if _fighting or is_dead():
		return
	_fighting = true
	_far_time = 0.0
	if not _met:
		_met = true
		if hud != null:
			hud.set_style(hud_style)
			hud.show_title(title_text, subtitle_text, 1.2)
		NelvarOneShotSound.play(get_parent(), call_stream, global_position, 0.0, 1.0, 0.0)
	_show_bar()
	fight_started.emit()
	_on_fight_begun()


## Every physics frame, from the boss: the fight begins once the player is noticed; the bar
## goes with the player far off and comes back with them.
func _update_boss(delta: float) -> void:
	_seek_player()
	if not _fighting:
		if _noticed():
			begin_fight()
		return
	var far := not _player_alive() or _player.global_position.distance_to(global_position) > bar_range
	_far_time = _far_time + delta if far else 0.0
	if _bar_up and _far_time > bar_lost_time:
		_hide_bar(1.0)
	elif not _bar_up and not far:
		_show_bar()


## The player alive, within notice_range and in sight.
func _noticed() -> bool:
	if not _player_alive():
		return false
	if _player.global_position.distance_squared_to(global_position) > notice_range * notice_range:
		return false
	var player := _player as NelvarPlayer
	return player == null or player.can_see(global_position)


func _show_bar() -> void:
	if _bar_up:
		return
	_bar_up = true
	bar_shown.emit(true)
	if hud == null:
		return
	hud.set_style(hud_style)
	hud.track(self, display_name, phase_shares.size(), 0.6, bar_colors, false)
	hud.show_phase(phase)
	hud.set_phase_line(_phase_name())
	health_changed.emit(health, max_health)


func _hide_bar(time: float) -> void:
	if not _bar_up:
		return
	_bar_up = false
	bar_shown.emit(false)
	if hud != null:
		hud.untrack()
		hud.fade_out(time)


func _phase_name() -> String:
	return phase_names[phase] if phase < phase_names.size() else ""


func _find_hud() -> NelvarBossHud:
	var node := get_parent()
	while node != null:
		var ui: Variant = node.get(&"ui")
		if ui is Node:
			return (ui as Node).get(&"boss_hud") as NelvarBossHud
		node = node.get_parent()
	return null


# --- NelvarEnemy ---------------------------------------------------------------------

## R compression, ever shorter in a row (hold_fade), none after hold_stacks (hold_memory).
func apply_hold(duration: float) -> void:
	if is_dead() or duration <= 0.0:
		return
	var now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
	if now >= _hold_memory_until:
		_holds = 0
	if _holds >= hold_stacks:
		return
	var held := duration * pow(hold_fade, _holds)
	_holds += 1
	_hold_memory_until = now + held + hold_memory
	super(held)


## The mini-boss behind `target`: itself or its hurtbox; null for anyone else.
static func of(target: Node) -> NelvarMiniBoss:
	if target is NelvarEnemyHurtbox:
		return (target as NelvarEnemyHurtbox).enemy as NelvarMiniBoss
	return target as NelvarMiniBoss


## The Air Wanderer's wave (NelvarWindWave), in place of apply_knockback(): it is moved as
## by any push (knockback_scale), but what it began goes on. A boss that has a trick of its
## own against the wave (the beetle tilts) adds it in an override.
func wind_push(force: Vector2) -> void:
	if is_dead() or _squeeze_left > 0.0:
		return
	_knockback_velocity += force * knockback_scale


## The Air Wanderer's compression (NelvarWindCompression), in place of apply_hold(): it is
## hurt (the compression deals that), but neither held nor broken off. A boss that has a
## trick of its own against it (the beetle is thrown on its back) adds it in an override.
func wind_hold(_duration: float) -> void:
	pass


func _on_hurt() -> void:
	health_changed.emit(maxf(health, 0.0), max_health)
	begin_fight()
	while phase + 1 < phase_shares.size() and health > 0.0 and health <= max_health * phase_shares[phase + 1]:
		phase += 1
		phase_changed.emit(phase)
		if hud != null and _bar_up:
			hud.set_phase_line(_phase_name())
		_enter_phase(phase)
	_on_boss_hurt()


## The reward's kills grow the level and the adaptation meter, not the Rejection.
func _count_kill() -> void:
	get_tree().call_group(&"player", &"register_kill", kill_share, false)


func _die() -> void:
	super()
	_seek_player()
	if _player_alive():
		var director := _player.get_node_or_null(^"Mutations") as NelvarMutationDirector
		if director != null:
			director.ripen_now()
	if hud != null and _bar_up:
		hud.show_title(DEFEAT_TITLE, display_name, 1.2)
	_hide_bar(2.0)
	defeated.emit()


# --- hooks: what a concrete mini-boss adds ---------------------------------------------

## Its fight began (out of the lair).
func _on_fight_begun() -> void:
	pass


## Phase `index` began (its share of health reached).
func _enter_phase(_index: int) -> void:
	pass


## Hit and still alive or not, after the bar and the phases.
func _on_boss_hurt() -> void:
	pass
