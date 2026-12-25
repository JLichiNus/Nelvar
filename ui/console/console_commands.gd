class_name NelvarConsoleCommands
extends RefCounted
## The game's console commands: mutations, health, enemies, abilities, the
## player's place and the run itself. Every command looks the player up when
## it runs, so the same commands serve the air location, the Void and the
## test arena, and survive a restart. Before a run (the Wanderer choice) there are the
## modified run's own: where and with what seed it starts. `/modified` makes the run
## modified until the main menu (GameMode); a standard one has only it and `/help`, unless
## the settings let every command in (GameSettings.console_without_modified): then the first
## closed one makes the run modified as it runs (_unlock()).

const N := preload("res://ui/console/console_node.gd")
const ENEMIES := {
	# The red hopper without a landing appears only from here (and in tests).
	"hopper": {"scene": "res://enemies/hopper/hopper.tscn", "title": "Прыгун (красный, без стихии)"},
	"hopper_earth": {"scene": "res://enemies/hopper/earth/hopper_earth.tscn", "title": "Прыгун Земли: смола"},
	"hopper_air": {"scene": "res://enemies/hopper/air/hopper_air.tscn", "title": "Прыгун Воздуха: вихрь"},
	"hopper_fire": {"scene": "res://enemies/hopper/fire/hopper_fire.tscn", "title": "Прыгун Огня: лава (только в кратере)"},
	"hopper_ice": {"scene": "res://enemies/hopper/ice/hopper_ice.tscn", "title": "Прыгун Льда: шипы"},
	"whistler": {"scene": "res://enemies/whistler/whistler.tscn", "title": "Свистун"},
	"runner": {"scene": "res://enemies/runner/runner.tscn", "title": "Бегунок"},
	"butterfly": {"scene": "res://enemies/butterfly/butterfly.tscn", "title": "Бабочка"},
	"mosquito": {"scene": "res://enemies/mosquito/mosquito.tscn", "title": "Комар"},
	"shield": {"scene": "res://enemies/shield_bearer/shield_bearer.tscn", "title": "Щитоносец"},
	"ptero": {"scene": "res://enemies/pterodactyl/pterodactyl.tscn", "title": "Птица (птеродактиль)"},
	"salamander": {"scene": "res://enemies/salamander/salamander.tscn", "title": "Саламандра"},
	# Only in lava: it comes up in the nearest lava to the cursor.
	"shark": {"scene": "res://enemies/shark/shark.tscn", "title": "Огненная акула (только в лаве)"},
	# Several come as one column on one trail.
	"ants": {"scene": "res://enemies/ants/ant.tscn", "title": "Муравьи"},
	# Several come as one band; three of it may stick into a clump.
	"snowballs": {"scene": "res://enemies/snowball/snowball.tscn", "title": "Снежные шарики"},
	# Comes with a web of its own at the cursor and sits in the crown over it.
	"spider": {"scene": "res://enemies/spider/spider.tscn", "title": "Паук-тенётник (с сетью)"},
	# Asleep at the cursor, passing for a puffball (on the map's pixel grid); its clouds are the
	# giant forest's, or its own off it (NelvarSporeClouds.find_or_make).
	"mushroom": {"scene": "res://enemies/mushroom/mushroom.tscn", "title": "Гриб (спит под видом дождевика)"},
	# On the ceiling over the cursor: the dark hall's, or a circle round the cursor off one.
	"icicler": {"scene": "res://enemies/icicler/icicler.tscn", "title": "Сосульник (на потолке)"},
	"skater": {"scene": "res://enemies/skater/skater.tscn", "title": "Конькобежец"},
	# Under the clouds at the cursor; with no sky there it still comes, and comes up anywhere.
	"cloud_ray": {"scene": "res://enemies/cloud_ray/cloud_ray.tscn", "title": "Облачный скат (за краем островов)"},
	# The thicket's mini-boss, at once in its fight with its bar (where the map has one), with
	# no lair: it neither caps the Rejection nor joins the objectives.
	"rhino": {"scene": "res://enemies/rhino_beetle/rhino_beetle.tscn", "title": "Жук-носорог (мини-босс, сразу в бою)"},
	# The volcano's mini-boss, the same way: it stands up and fights.
	"giant": {"scene": "res://enemies/fire_giant/fire_giant.tscn", "title": "Огненный гигант (мини-босс, сразу в бою)"},
	# The ice cave's mini-boss: in its fight at once, out of any wall; off the cave the floor grips everywhere.
	"beast": {"scene": "res://enemies/frozen_beast/frozen_beast.tscn", "title": "Вмёрзший (мини-босс, сразу в бою)"},
	# The islands' mini-boss: in its fight at once, with no lair; off the islands there is no sky.
	"jelly": {"scene": "res://enemies/sky_jelly/sky_jelly.tscn", "title": "Небесная медуза (мини-босс, сразу в бою)"},
}
## Who picks a mutation, as typed in commands.
const OWNERS := {
	"air": NelvarMutation.Version.AIR,
	"earth": NelvarMutation.Version.EARTH,
	"fire": NelvarMutation.Version.FIRE,
	"ice": NelvarMutation.Version.ICE,
	"spontaneous": NelvarMutation.SPONTANEOUS,
}
## Every place the console opens at (NelvarCommandTree.Place).
const EVERYWHERE := NelvarCommandTree.Place.RUN | NelvarCommandTree.Place.MENU
## Seeds are 32-bit (NelvarRunState.pick_seed()).
const MAX_SEED := 4294967295
const MAX_SPAWN := 50
## Several spawned enemies scatter this far around the cursor.
const SPAWN_SCATTER := 70.0
## A Fire Shark not over lava comes up in the nearest lava this near the cursor.
const SHARK_LAVA_REACH := 300.0
## Several spiders: each with its own web, this far apart.
const SPIDER_SCATTER := 260.0
const APPEAR_DURATION := 0.3
## Damage that kills any ordinary enemy at once.
const KILL_DAMAGE := 1.0e9

var _tree: NelvarCommandTree
var _scene_tree: SceneTree


func _init(tree: NelvarCommandTree, scene_tree: SceneTree) -> void:
	_tree = tree
	_scene_tree = scene_tree


func register() -> void:
	_tree.unlocking.connect(_unlock)
	_tree.add(_help())
	_tree.add(_modified())
	_tree.add(_start())
	_tree.add(_seed())
	_tree.add(_mutation())
	_tree.add(_hp())
	_tree.add(_god())
	_tree.add(_cooldowns())
	_tree.add(_zoom())
	_tree.add(_level())
	_tree.add(_spawn())
	_tree.add(_kill())
	_tree.add(_mini_boss())
	_tree.add(_shed())
	_tree.add(_mark())
	_tree.add(_nest())
	_tree.add(_cache())
	_tree.add(_spawner())
	_tree.add(_threat())
	_tree.add(_tp())
	_tree.add(_timescale())
	_tree.add(_rejection_command())
	_tree.add(_stats())
	_tree.add(_restart())


# --- help --------------------------------------------------------------------

func _help() -> NelvarConsoleNode:
	var help := N.literal("help", "список команд").runs(func(_a: Dictionary) -> void:
		for root in _tree.roots():
			_tree.info("/%s — %s" % [root.name, root.hint])
		_tree.info("Tab — дополнить, ↑↓ — подсказки и история.")
	).then(N.choice("command", _command_options).runs(func(a: Dictionary) -> void:
		var root := _tree.find_root(a["command"])
		for usage in _tree.usages(root):
			_tree.info("%s — %s" % [usage["usage"], usage["hint"]])))
	return help.used_at(EVERYWHERE).for_everyone()


# --- the mode and the run's start ---------------------------------------------

func _modified() -> NelvarConsoleNode:
	var modified := N.literal("modified", "модифицированный режим: все команды, до главного меню").runs(
		func(_a: Dictionary) -> void:
			if _mode().modified:
				_tree.info("Режим уже модифицированный: все команды открыты.")
				return
			_mode().set_modified()
			_tree.good("Модифицированный режим: все команды открыты, список — /help.")
			_tree.info("Забег не засчитывается. Режим сбросится в главном меню."))
	return modified.used_at(EVERYWHERE).for_everyone()


## A closed command runs in a standard run (NelvarCommandTree.auto_unlock): the run turns
## modified first, as /modified would, and the console warns before the command answers.
func _unlock() -> void:
	if _mode().modified:
		return
	_mode().set_modified()
	_tree.info("Модифицированный режим включён: забег не засчитывается, до главного меню.")


func _start() -> NelvarConsoleNode:
	var start := N.literal("start", "карта, с которой начнётся забег").runs(func(_a: Dictionary) -> void:
		var chosen := NelvarLocations.catalog().find(_flow().chosen_start)
		_tree.info("Забег начнётся: %s." % (_map_title(chosen) if chosen != null else "случайная карта"))
	).then(N.literal("random", "случайная карта, как обычно").runs(func(_a: Dictionary) -> void:
		_flow().chosen_start = StringName()
		_tree.good("Забег начнётся: случайная карта.")
	), [N.choice("map", _map_options).runs(func(a: Dictionary) -> void:
		var chosen := NelvarLocations.catalog().find(StringName(a["map"]))
		_flow().chosen_start = chosen.id
		_tree.good("Забег начнётся: %s." % _map_title(chosen)))])
	return start.used_at(NelvarCommandTree.Place.MENU)


func _map_options() -> Array:
	var result := []
	for location in NelvarLocations.catalog().locations:
		result.append({"text": String(location.id), "hint": _map_title(location)})
	return result


static func _map_title(location: NelvarLocationDef) -> String:
	return location.title if not location.title.is_empty() else String(location.id)


func _seed() -> NelvarConsoleNode:
	var chosen_seed := N.literal("seed", "сид следующего забега").runs(func(_a: Dictionary) -> void:
		var chosen: int = _flow().chosen_seed
		_tree.info("Сид следующего забега: %s." % (str(chosen) if chosen >= 0 else "случайный"))
	).then(N.literal("random", "случайный, как обычно").runs(func(_a: Dictionary) -> void:
		_flow().chosen_seed = -1
		_tree.good("Сид следующего забега: случайный.")
	), [N.integer("number", 0, MAX_SEED).runs(func(a: Dictionary) -> void:
		_flow().chosen_seed = a["number"]
		_tree.good("Следующий забег — с сидом %d." % a["number"]))])
	return chosen_seed.used_at(NelvarCommandTree.Place.MENU)


func _command_options() -> Array:
	var result := []
	for root in _tree.roots():
		result.append({"text": root.name, "hint": root.hint})
	return result


# --- mutation ------------------------------------------------------------------

func _mutation() -> NelvarConsoleNode:
	# /mutation give <id> [stage] [owner]: the owner may also come right after the id.
	var give_stage := N.integer("stage", 1, NelvarMutation.STAGE_NAMES.size()) \
		.described("тир").runs(_give).then(N.choice("owner", _owner_options).runs(_give))
	var give_id := N.choice("id", _all_mutation_options).runs(_give) \
		.then(give_stage, [N.choice("owner", _owner_options).runs(_give)])
	return N.literal("mutation", "мутации: выдать, улучшить, убрать").then(
		N.literal("give", "выдать мутацию (следующий тир или указанный)").then(give_id), [
		N.literal("upgrade", "поднять мутацию на следующий тир").then(
			N.literal("all", "все полученные").runs(_upgrade_all), [
			N.choice("id", _upgradable_options).runs(_upgrade)]),
		N.literal("remove", "убрать мутацию").then(
			N.literal("all", "все полученные").runs(_remove_all), [
			N.choice("id", _owned_options).runs(_remove)]),
		N.literal("list", "полученные мутации").runs(_list_owned),
		N.literal("catalog", "все мутации игры").runs(_list_catalog),
		N.literal("ripen", "мутация созревает сейчас").runs(_ripen).then(
			N.choice("owner", _owner_options).runs(_ripen)),
		N.literal("adapt", "добавить адаптации").then(
			N.number("amount", 0.0).runs(_adapt)),
	])


func _give(a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var mutation := director.find(StringName(a["id"]))
	var stage: int = a.get("stage", director.next_stage(mutation))
	if stage > mutation.max_stage:
		_tree.error("%s: тир %s — уже последний." % [mutation.title,
			NelvarMutation.stage_name(mutation.max_stage)])
		return
	var owner: int = OWNERS.get(a.get("owner", ""), director.player_version)
	director.grant(mutation.id, stage, owner)
	_tree.good("Выдана мутация %s %s." % [mutation.title, NelvarMutation.stage_name(stage)])


func _upgrade(a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var mutation := director.find(StringName(a["id"]))
	var stage := director.stage_of(mutation.id)
	if stage == 0:
		_tree.error("%s ещё не получена: /mutation give %s" % [mutation.title, mutation.id])
	elif stage >= mutation.max_stage:
		_tree.error("%s: тир %s — уже последний." % [mutation.title, NelvarMutation.stage_name(stage)])
	else:
		director.grant(mutation.id, stage + 1)
		_tree.good("%s: тир %s." % [mutation.title, NelvarMutation.stage_name(stage + 1)])


func _upgrade_all(_a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var count := 0
	for entry in director.owned():
		var mutation: NelvarMutation = entry["mutation"]
		if entry["stage"] < mutation.max_stage:
			director.grant(mutation.id, entry["stage"] + 1)
			count += 1
	if count == 0:
		_tree.error("Улучшать нечего.")
	else:
		_tree.good("Улучшено мутаций: %d." % count)


func _remove(a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var mutation := director.find(StringName(a["id"]))
	director.remove(mutation.id)
	_tree.good("Убрана мутация %s." % mutation.title)


func _remove_all(_a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var owned := director.owned()
	for entry in owned:
		director.remove((entry["mutation"] as NelvarMutation).id)
	if owned.is_empty():
		_tree.error("Мутаций нет.")
	else:
		_tree.good("Убрано мутаций: %d." % owned.size())


func _list_owned(_a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var owned := director.owned()
	if owned.is_empty():
		_tree.info("Мутаций нет.")
	for entry in owned:
		var mutation: NelvarMutation = entry["mutation"]
		var owners := PackedStringArray()
		for owner: int in entry["owners"]:
			owners.append(NelvarMutation.version_name(owner))
		_tree.info("%s — %s %s/%s (%s)" % [mutation.id, mutation.title,
			NelvarMutation.stage_name(entry["stage"]), NelvarMutation.stage_name(mutation.max_stage),
			", ".join(owners)])


func _list_catalog(_a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	for mutation in director.catalog():
		var stage := director.stage_of(mutation.id)
		var reached := " · есть %s" % NelvarMutation.stage_name(stage) if stage > 0 else ""
		_tree.info("%s — %s, тиров: %d%s" % [mutation.id, mutation.title, mutation.max_stage, reached])


func _ripen(a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	var owner: int = OWNERS.get(a.get("owner", ""), -2)
	if director.ripen_now(owner):
		_tree.good("Мутация созрела.")
	else:
		_tree.error("Твоя мутация уже ждёт выбора.")


func _adapt(a: Dictionary) -> void:
	var director := _director()
	if director == null:
		return
	if director.has_pending():
		_tree.error("Твоя мутация ждёт выбора: шкала стоит.")
		return
	director.add_adaptation(a["amount"])
	_tree.good("Адаптация: %s/%s." % [_num(director.adaptation), _num(director.threshold)])


func _all_mutation_options() -> Array:
	var director := _director(false)
	var result := []
	if director == null:
		return result
	for mutation in director.catalog():
		result.append({"text": String(mutation.id), "hint": _mutation_hint(director, mutation)})
	return result


func _upgradable_options() -> Array:
	var director := _director(false)
	var result := []
	if director == null:
		return result
	for entry in director.owned():
		var mutation: NelvarMutation = entry["mutation"]
		if entry["stage"] < mutation.max_stage:
			result.append({"text": String(mutation.id), "hint": _mutation_hint(director, mutation)})
	return result


func _owned_options() -> Array:
	var director := _director(false)
	var result := []
	if director == null:
		return result
	for entry in director.owned():
		var mutation: NelvarMutation = entry["mutation"]
		result.append({"text": String(mutation.id), "hint": _mutation_hint(director, mutation)})
	return result


func _mutation_hint(director: NelvarMutationDirector, mutation: NelvarMutation) -> String:
	var stage := director.stage_of(mutation.id)
	if stage == 0:
		return mutation.title
	return "%s %s/%s" % [mutation.title, NelvarMutation.stage_name(stage),
		NelvarMutation.stage_name(mutation.max_stage)]


func _owner_options() -> Array:
	var result := []
	for key: String in OWNERS:
		result.append({"text": key, "hint": NelvarMutation.version_name(OWNERS[key])})
	return result


# --- hp, god, cooldowns, level -------------------------------------------------

func _hp() -> NelvarConsoleNode:
	return N.literal("hp", "здоровье игрока").then(
		N.literal("add", "вылечить").then(N.number("amount", 0.0).runs(func(a: Dictionary) -> void:
			_change_health(func(p: NelvarPlayer) -> float: return p.health + a["amount"]))), [
		N.literal("remove", "отнять (мимо брони и неуязвимости)").then(
			N.number("amount", 0.0).runs(func(a: Dictionary) -> void:
				_change_health(func(p: NelvarPlayer) -> float: return p.health - a["amount"]))),
		N.literal("set", "задать здоровье").then(N.number("amount", 0.0).runs(func(a: Dictionary) -> void:
			_change_health(func(_p: NelvarPlayer) -> float: return a["amount"]))),
		N.literal("full", "полное здоровье").runs(func(_a: Dictionary) -> void:
			_change_health(func(p: NelvarPlayer) -> float: return p.get_max_health())),
		N.literal("max", "базовый максимум здоровья").then(
			N.number("amount", 1.0).runs(func(a: Dictionary) -> void:
				var player := _player()
				if player == null:
					return
				player.stats.set_base(&"max_health", a["amount"])
				_report_health(player))),
	])


func _change_health(target: Callable) -> void:
	var player := _player()
	if player == null:
		return
	if player.is_dead():
		_tree.error("Игрок мёртв.")
		return
	player.set_health(target.call(player))
	_report_health(player)


func _report_health(player: NelvarPlayer) -> void:
	_tree.good("Здоровье: %s/%s." % [_num(player.health), _num(player.get_max_health())])


func _god() -> NelvarConsoleNode:
	var set_god := func(on: bool) -> void:
		var player := _player()
		if player == null:
			return
		player.god_mode = on
		_tree.good("Бессмертие %s." % ("включено" if on else "выключено"))
	return N.literal("god", "бессмертие: переключить").runs(func(_a: Dictionary) -> void:
		var player := _player()
		if player != null:
			set_god.call(not player.god_mode)
	).then(N.literal("on").runs(func(_a: Dictionary) -> void: set_god.call(true)), [
		N.literal("off").runs(func(_a: Dictionary) -> void: set_god.call(false))])


func _cooldowns() -> NelvarConsoleNode:
	var set_free := func(free: bool) -> void:
		var player := _player()
		if player == null:
			return
		player.no_cooldowns = free
		player.reset_cooldowns()
		_tree.good("Перезарядка %s." % ("выключена" if free else "включена"))
	return N.literal("cooldowns", "перезарядка способностей").then(
		N.literal("reset", "всё готово сейчас").runs(func(_a: Dictionary) -> void:
			var player := _player()
			if player != null:
				player.reset_cooldowns()
				_tree.good("Способности готовы.")), [
		N.literal("off", "без перезарядки").runs(func(_a: Dictionary) -> void: set_free.call(true)),
		N.literal("on", "обычная перезарядка").runs(func(_a: Dictionary) -> void: set_free.call(false)),
	])


func _zoom() -> NelvarConsoleNode:
	var set_free := func(on: bool) -> void:
		var player := _player()
		if player == null:
			return
		player.free_zoom = on
		_tree.good("Свободный зум %s." % ("включён" if on else "выключен"))
	return N.literal("zoom", "бесконечное приближение/отдаление: переключить").runs(func(_a: Dictionary) -> void:
		var player := _player()
		if player != null:
			set_free.call(not player.free_zoom)
	).then(N.literal("on").runs(func(_a: Dictionary) -> void: set_free.call(true)), [
		N.literal("off").runs(func(_a: Dictionary) -> void: set_free.call(false))])


func _level() -> NelvarConsoleNode:
	var set_level := func(value: int) -> void:
		var player := _player()
		if player == null:
			return
		# A jump to `value` with no kills toward the next level.
		player.level = maxi(value, 1)
		player.level_kills = 0
		player.level_changed.emit(player.level, player.level_kills, player.kills_to_next_level())
		_tree.good("Уровень %d." % player.level)
	return N.literal("level", "уровень игрока").then(
		N.literal("set", "задать уровень").then(N.integer("level", 1).runs(func(a: Dictionary) -> void:
			set_level.call(a["level"]))), [
		N.literal("add", "добавить уровней").then(N.integer("levels").runs(func(a: Dictionary) -> void:
			var player := _player()
			if player != null:
				set_level.call(player.level + int(a["levels"])))),
	])


# --- enemies -------------------------------------------------------------------

func _spawn() -> NelvarConsoleNode:
	return N.literal("spawn", "призвать врагов к курсору").then(
		N.choice("enemy", _enemy_options).runs(_spawn_enemies).then(
			N.integer("count", 1, MAX_SPAWN).runs(_spawn_enemies).then(
				N.literal("tempered", "закалённые (у кого есть закалённый приём)").runs(
					func(a: Dictionary) -> void: _spawn_enemies(a, true)))))


func _spawn_enemies(a: Dictionary, tempered := false) -> void:
	var player := _player()
	if player == null:
		return
	var kind: Dictionary = ENEMIES[a["enemy"]]
	var scene := load(kind["scene"]) as PackedScene
	var count: int = a.get("count", 1)
	var spawner := _spawner_node()
	var parent: Node2D = spawner if spawner != null else player.get_parent() as Node2D
	var center := player.get_global_mouse_position()
	var ground := spawner.get_ground() if spawner != null else null
	var group: Array[NelvarEnemy] = []
	var placed := 0
	if a["enemy"] == "spider":
		_spawn_spiders(scene, parent, center, count, ground)
		_tree.good("Призвано: %s × %d." % [kind["title"], count])
		return
	for i in count:
		var enemy := scene.instantiate() as Node2D
		var offset := Vector2.ZERO
		if i > 0:
			offset = Vector2.from_angle(randf() * TAU) * randf_range(SPAWN_SCATTER * 0.3, SPAWN_SCATTER)
		var at := center + offset
		if enemy is NelvarShark:
			at = NelvarShark.lava_near(ground, at, SHARK_LAVA_REACH)
			if at == Vector2.INF:
				enemy.free()
				continue
		placed += 1
		enemy.position = parent.to_local(at)
		var foe := enemy as NelvarEnemy
		if foe != null:
			# As the spawner makes its own: the map's ground (hoppers keep off its drops, a
			# fire hopper's lava comes from the crater), its number (late moves, a
			# mini-boss's health) and the threat step's health.
			if spawner != null:
				foe.ground = spawner.get_ground()
				foe.location_number = spawner.map_number()
				spawner.dress(foe)
			foe.tempered = tempered
		parent.add_child(enemy)
		if enemy.has_method("play_spawn_animation"):
			enemy.call("play_spawn_animation", APPEAR_DURATION)
		if enemy is NelvarMiniBoss:
			_ready_mini_boss(enemy as NelvarMiniBoss)
		elif enemy is NelvarEnemy:
			group.append(enemy)
	if group.size() > 1:
		group[0].gather(group)
	if placed == 0:
		_tree.error("Акуле нужна лава: подведи курсор к лаве кратера.")
		return
	_tree.good("Призвано: %s × %d." % [kind["title"], placed])


## Spiders, each with a web of its own (NelvarSpider.place_with_web); under the crowns of a
## map that has them (its ground knows sun_at) it notices the player only in the shade.
func _spawn_spiders(scene: PackedScene, parent: Node2D, center: Vector2, count: int, ground: NelvarGround) -> void:
	for i in count:
		var at := center + Vector2(SPIDER_SCATTER * i, 0.0)
		var spider := NelvarSpider.place_with_web(scene, parent, at, randi())
		spider.ground = ground
		var spawner := _spawner_node()
		if spawner != null:
			spider.location_number = spawner.map_number()
		if ground != null and ground.has_method("sun_at"):
			spider.crown_cover = ground


func _kill() -> NelvarConsoleNode:
	var options := func() -> Array:
		var result := _enemy_options()
		result.append({"text": "boss", "hint": "Единственный: удар на всю полосу фазы"})
		return result
	return N.literal("kill", "убить врагов (без аргумента — всех, кроме боссов)").runs(_kill_enemies).then(
		N.choice("enemy", options).runs(_kill_enemies))


func _kill_enemies(a: Dictionary) -> void:
	var which: String = a.get("enemy", "")
	var count := 0
	var spared := 0
	for node in _scene_tree.get_nodes_in_group(&"enemies"):
		if not node.has_method("take_damage"):
			continue
		if node is NelvarTheOne:
			if which == "boss":
				var boss := node as NelvarTheOne
				boss.take_damage(maxf(boss.health, 1.0))
				count += 1
			continue
		# A mini-boss only by its name (/kill rhino, /miniboss kill).
		if node is NelvarMiniBoss and which.is_empty():
			spared += 1
			continue
		if which.is_empty() or _kind_of(node) == which:
			# Not a hit: a guard (the Sky Jelly up on its gas) would take it all.
			if node is NelvarEnemy:
				(node as NelvarEnemy).slay()
			else:
				node.call("take_damage", KILL_DAMAGE)
			count += 1
	var note := " Мини-босса убивает /miniboss kill." if spared > 0 else ""
	if count == 0 and spared == 0:
		_tree.error("Некого убивать.")
	else:
		_tree.good("Убито: %d.%s" % [count, note])


## A mini-boss from the console: in its fight at once, with the map's falling acorns and
## puffballs where it has them (untyped: any map).
func _ready_mini_boss(boss: NelvarMiniBoss) -> void:
	var scene := _scene_tree.current_scene
	if boss is NelvarRhinoBeetle and scene != null:
		var beetle := boss as NelvarRhinoBeetle
		beetle.falling = scene.get(&"falling") as NelvarFalling
		beetle.puffballs = scene.get(&"puffballs") as NelvarPuffballs
	boss.begin_fight()


func _mini_boss() -> NelvarConsoleNode:
	return N.literal("miniboss", "мини-босс карты: где он").runs(_where_mini_boss).then(
		N.literal("kill", "убить его (с наградой): проверить переходы без боя").runs(_kill_mini_boss))


func _where_mini_boss(_a: Dictionary) -> void:
	var player := _player()
	if player == null:
		return
	var boss := _find_mini_boss()
	if boss == null:
		_tree.error("На карте нет живого мини-босса.")
		return
	# Not out yet (held in its lair): its place under the map's actors, which stand at the origin.
	var at := boss.global_position if boss.is_inside_tree() else boss.position
	_tree.info("Мини-босс %s: %s — %s от тебя%s." % [boss.display_name, NelvarCommandTree.point(at),
		_num(roundf(at.distance_to(player.global_position))),
		"" if boss.is_inside_tree() else "; ещё не выпущен на карту"])


## The map's live mini-boss (its own, else any called from the console); null if none.
func _find_mini_boss() -> NelvarMiniBoss:
	var scene := _scene_tree.current_scene
	var found: Variant = scene.get(&"mini_boss") if scene != null else null
	var boss: NelvarMiniBoss = found if is_instance_valid(found) and found is NelvarMiniBoss else null
	if boss != null and not boss.is_dead():
		return boss
	for node in _scene_tree.get_nodes_in_group(&"enemies"):
		if node is NelvarMiniBoss and not (node as NelvarMiniBoss).is_dead():
			return node
	return null


## The map's mini-boss dies as if killed (its reward, +10% Rejection, the objective); with
## none on the map, one called from the console.
func _kill_mini_boss(_a: Dictionary) -> void:
	var boss := _find_mini_boss()
	if boss == null:
		_tree.error("На карте нет живого мини-босса.")
		return
	if not boss.is_inside_tree():
		_tree.error("Мини-босс ещё не выпущен на карту.")
		return
	boss.slay()
	_tree.good("Мини-босс убит: %s." % boss.display_name)


## Линька (GDD §3.6): where the map's is and what it would do now; `here` puts a new one
## at the player, with the map's cast skin where it can stand (put_shed()), else the circle
## alone; `next` makes the next map have one (NelvarShed.forced), `next off` takes that back.
func _shed() -> NelvarConsoleNode:
	return N.literal("shed", "Линька карты: где она и можно ли сбросить").runs(func(_a: Dictionary) -> void:
		if NelvarShed.forced:
			_tree.info("Следующая карта будет с Линькой.")
		if _scene_tree.get_first_node_in_group(&"player") == null and NelvarShed.forced:
			return
		var player := _player()
		if player == null:
			return
		var sheds := _sheds()
		if sheds.is_empty():
			_tree.error("На этой карте нет Линьки.")
			return
		for shed in sheds:
			var at := shed.global_position
			_tree.info("Линька: %s — %s от тебя; %s." % [NelvarCommandTree.point(at),
				_num(roundf(at.distance_to(player.global_position))), _shed_state(shed, player)])
	).then(N.literal("here", "новая Линька у игрока (с телом, где оно встанет)").runs(_put_shed), [
		N.literal("next", "следующая карта — с Линькой").runs(_force_shed).then(
			N.literal("off", "отменить").runs(_unforce_shed))]).used_at(EVERYWHERE)


func _force_shed(_a: Dictionary) -> void:
	NelvarShed.forced = true
	_tree.good("Следующая карта будет с Линькой (Пустота пропускается).")


func _unforce_shed(_a: Dictionary) -> void:
	NelvarShed.forced = false
	_tree.good("Следующая карта — как выпадет.")


func _put_shed(_a: Dictionary) -> void:
	var player := _player()
	if player == null:
		return
	var scene := _scene_tree.current_scene
	var near := player.global_position
	var shed: NelvarShed = scene.call(&"put_shed", near) if scene.has_method(&"put_shed") else null
	if shed != null:
		_tree.good("Линька в %s от тебя: встань в круг." % _num(roundf(shed.global_position.distance_to(near))))
		return
	shed = NelvarShed.new()
	shed.name = "ConsoleShed"
	shed.map = scene if scene.has_method(&"say") else null
	(player.owner if player.owner != null else scene).add_child(shed)
	shed.global_position = near + Vector2(0.0, shed.radius * 2.0)
	var why := " (телу нужна опора рядом: ствол великана или южная стена)" if scene.has_method(&"put_shed") else ""
	_tree.good("Линька под игроком, только круг%s: встань в круг." % why)


## Следы версий (GDD §3.7): where the map's are and what each would do now; with a
## version, a new one of it (the circle and its light) at the player.
func _mark() -> NelvarConsoleNode:
	return N.literal("mark", "Следы версий: где они и можно ли начать").runs(func(_a: Dictionary) -> void:
		var player := _player()
		if player == null:
			return
		var marks := _version_marks()
		if marks.is_empty():
			_tree.error("На этой карте нет Следов версий.")
			return
		for mark in marks:
			var at := mark.global_position
			_tree.info("След %s: %s — %s от тебя; %s." % [NelvarMutation.version_name(mark.version),
				NelvarCommandTree.point(at), _num(roundf(at.distance_to(player.global_position))),
				_mark_state(mark, player)])
	).then(N.choice("version", _version_options).runs(func(a: Dictionary) -> void:
		var player := _player()
		if player == null:
			return
		var scene := _scene_tree.current_scene
		var parent := player.get_parent() if player.get_parent() != null else scene
		var version: int = OWNERS[a["version"]]
		var look := NelvarVersionMarkLook.new()
		look.setup(version, randi())
		parent.add_child(look)
		var mark := NelvarVersionMark.new()
		mark.name = "ConsoleMark"
		mark.version = version
		mark.map = scene if scene.has_method(&"say") else null
		mark.spawner = _spawner_node()
		mark.look = look
		(player.owner if player.owner != null else scene).add_child(mark)
		mark.global_position = player.global_position + Vector2(0.0, mark.radius * 2.0)
		look.global_position = mark.global_position
		_tree.good("След %s под игроком: встань в круг." % NelvarMutation.version_name(version))))


func _version_options() -> Array:
	var result := []
	for key: String in OWNERS:
		if OWNERS[key] != NelvarMutation.SPONTANEOUS:
			result.append({"text": key, "hint": NelvarMutation.version_name(OWNERS[key])})
	return result


func _version_marks() -> Array[NelvarVersionMark]:
	var result: Array[NelvarVersionMark] = []
	var scene := _scene_tree.current_scene
	if scene != null:
		for node in scene.find_children("*", "Node2D", true, false):
			if node is NelvarVersionMark:
				result.append(node)
	return result


static func _mark_state(mark: NelvarVersionMark, player: NelvarPlayer) -> String:
	match mark.state(player):
		NelvarVersionMark.State.READY:
			return "можно начать"
		NelvarVersionMark.State.ACTIVE:
			return "испытание идёт, осталось %d с" % ceili(mark.time_left)
		NelvarVersionMark.State.SPENT:
			return "уже пройден"
		NelvarVersionMark.State.SILENT:
			return "версии молчат (Отвергнутое)"
	return "идёт бой с мини-боссом"


## Гнёзда (GDD §3.8): where the map's nests are, whose, how far and how whole; with an
## enemy of the map, a new nest of it just below the player (the map's look: put_nest());
## `kill` breaks the nearest whole one, its reward counted.
func _nest() -> NelvarConsoleNode:
	return N.literal("nest", "Гнёзда карты: где они и целы ли").runs(func(_a: Dictionary) -> void:
		var player := _player()
		if player == null:
			return
		var spawner := _spawner_node()
		var nests: Array[NelvarNest] = []
		if spawner != null:
			nests = spawner.nests()
		if nests.is_empty():
			_tree.error("На этой карте нет гнёзд.")
			return
		for nest in nests:
			var at := nest.global_position
			var far := at.distance_to(player.global_position)
			var state := "разбито" if nest.broken else "цело, %d%% здоровья, %s" % [
				roundi(nest.health_share() * 100.0),
				"ты рядом: его враги чаще" if far <= spawner.nest_reach else "ты далеко"]
			_tree.info("Гнездо %s: %s — %s от тебя; %s." % [_kind_title(nest.breeds()),
				NelvarCommandTree.point(at), _num(roundf(far)), state])
	).then(N.literal("kill", "разбить ближайшее целое гнездо (награда засчитывается)").runs(func(_a: Dictionary) -> void:
		var player := _player()
		var spawner := _spawner_node()
		if player == null or spawner == null:
			return
		var nearest: NelvarNest = null
		for nest in spawner.nests():
			if not nest.broken and (nearest == null or nest.global_position.distance_to(player.global_position)
					< nearest.global_position.distance_to(player.global_position)):
				nearest = nest
		if nearest == null:
			_tree.error("Целых гнёзд нет.")
			return
		nearest.take_damage(nearest.max_health * 100.0)
		_tree.good("Гнездо %s разбито." % _kind_title(nearest.breeds()))
	), [N.choice("enemy", _nest_options).runs(func(a: Dictionary) -> void:
		var player := _player()
		var spawner := _spawner_node()
		if player == null:
			return
		var scene := _scene_tree.current_scene
		var kind: NelvarEnemyKind = null
		if spawner != null:
			for each in spawner.enemy_kinds:
				if each.scene != null and each.scene.resource_path == ENEMIES[a["enemy"]]["scene"]:
					kind = each
		var at := player.global_position + Vector2(0.0, 90.0)
		var nest: NelvarNest = null
		if kind != null and scene.has_method(&"put_nest"):
			nest = scene.call(&"put_nest", kind, at, randi())
		if nest == null:
			_tree.error("Гнездо такого врага эта карта не ставит.")
			return
		_tree.good("Гнездо %s под игроком." % ENEMIES[a["enemy"]]["title"]))])


## Тайник (GDD §3.9): where the map's is, its way in, whether it is found, whether its way in
## is open (else how much of its ice is left) and how much its Источник holds (its Линьки:
## /shed); `here` puts a Источник just below the player (the map's look: put_spring(), else a
## ring); `open` opens its way in (the cave: the ice thaws); `solve` turns its prisms the
## right way; `next` makes the next map that has Тайники have one (NelvarCache.forced),
## `next off` takes that back.
func _cache() -> NelvarConsoleNode:
	return N.literal("cache", "Тайник карты: где он, вход, Источник").runs(func(_a: Dictionary) -> void:
		if NelvarCache.forced:
			_tree.info("Следующая карта с Тайниками будет с Тайником.")
		if _scene_tree.get_first_node_in_group(&"player") == null and NelvarCache.forced:
			return
		var player := _player()
		if player == null:
			return
		var cache := _map_cache()
		if cache == null:
			_tree.error("На этой карте нет Тайника.")
			return
		var here := player.global_position
		_tree.info("Тайник: %s — %s от тебя; %s." % [NelvarCommandTree.point(cache.where),
			_num(roundf(cache.where.distance_to(here))), "найден" if cache.found else "ещё не найден"])
		var gate := cache.gate if is_instance_valid(cache.gate) and not bool(cache.gate.call(&"is_dead")) else null
		var closed := ""
		if gate != null:
			closed = str(gate.call(&"state_text")) if gate.has_method(&"state_text") \
				else "закрыт, льда осталось %d%%" % roundi(float(gate.call(&"health_share")) * 100.0)
		_tree.info("Вход: %s — %s." % [NelvarCommandTree.point(cache.entrance), closed if gate != null else "открыт"])
		# The volcano: each bubble, the real one and the empty ones, with its signs.
		if is_instance_valid(cache.gate) and cache.gate.has_method(&"details"):
			for line: String in cache.gate.call(&"details"):
				_tree.info(line)
		if cache.spring != null:
			_tree.info("Источник: %s." % ("иссяк" if cache.spring.spent
				else "осталось %d%% максимума здоровья" % roundi(cache.spring.left * 100.0)))
	).then(N.literal("here", "Источник у игрока").runs(func(_a: Dictionary) -> void:
		var player := _player()
		if player == null:
			return
		var scene := _scene_tree.current_scene
		var near := player.global_position
		var spring: NelvarSpring = scene.call(&"put_spring", near) if scene.has_method(&"put_spring") else null
		if spring == null:
			spring = NelvarSpring.put(player.owner if player.owner != null else scene, null,
				near + Vector2(0.0, 88.0), 44.0)
		_tree.good("Источник в %s от тебя: встань в него." % _num(roundf(spring.global_position.distance_to(near))))
	), [N.literal("open", "открыть вход в Тайник").runs(func(_a: Dictionary) -> void:
		var cache := _map_cache()
		if cache == null or not is_instance_valid(cache.gate) or bool(cache.gate.call(&"is_dead")):
			_tree.error("Закрытого Тайника здесь нет.")
			return
		cache.gate.call(&"thaw")
		_tree.good("Вход в Тайник открывается.")
	), N.literal("solve", "решить головоломку Тайника").runs(func(_a: Dictionary) -> void:
		var cache := _map_cache()
		if cache == null or not is_instance_valid(cache.gate) or not cache.gate.has_method(&"solve") \
				or bool(cache.gate.call(&"is_dead")):
			_tree.error("Закрытого Тайника с головоломкой здесь нет.")
			return
		cache.gate.call(&"solve")
		_tree.good(str(cache.gate.call(&"solved_text")) if cache.gate.has_method(&"solved_text")
			else "Призмы повёрнуты: свет идёт ко входу.")
	), N.literal("next", "следующая карта с Тайниками — с Тайником").runs(func(_a: Dictionary) -> void:
		NelvarCache.forced = true
		_tree.good("Следующая карта с Тайниками будет с Тайником (в Пещере, на Вулкане, на Островах и в Чаще).")
	).then(N.literal("off", "отменить").runs(func(_a: Dictionary) -> void:
		NelvarCache.forced = false
		_tree.good("Тайник — как выпадет.")))]).used_at(EVERYWHERE)


func _map_cache() -> NelvarCache:
	var scene := _scene_tree.current_scene
	return scene.get(&"cache") as NelvarCache if scene != null and ("cache" in scene) else null


## The map's own enemies (its spawner's kinds), for /nest.
func _nest_options() -> Array:
	var result := []
	var spawner := _spawner_node()
	if spawner == null:
		return result
	for kind in spawner.enemy_kinds:
		var key := _kind_key(kind.scene.resource_path if kind.scene != null else "")
		if key != "":
			result.append({"text": key, "hint": ENEMIES[key]["title"]})
	return result


func _kind_key(path: String) -> String:
	for key: String in ENEMIES:
		if ENEMIES[key]["scene"] == path:
			return key
	return ""


func _kind_title(path: String) -> String:
	var key := _kind_key(path)
	return ENEMIES[key]["title"] if key != "" else path.get_file().get_basename()


func _sheds() -> Array[NelvarShed]:
	var result: Array[NelvarShed] = []
	var scene := _scene_tree.current_scene
	if scene != null:
		for node in scene.find_children("*", "Node2D", true, false):
			if node is NelvarShed:
				result.append(node)
	return result


static func _shed_state(shed: NelvarShed, player: NelvarPlayer) -> String:
	match shed.state(player):
		NelvarShed.State.READY:
			return "можно сбросить"
		NelvarShed.State.SPENT:
			return "уже использована"
		NelvarShed.State.EMPTY:
			return "сбрасывать нечего"
		NelvarShed.State.WEAK:
			return "не хватит сил (здоровья не больше половины)"
	return "идёт бой с мини-боссом"


func _spawner() -> NelvarConsoleNode:
	var set_spawning := func(on: bool) -> void:
		var spawner := _spawner_node()
		if spawner == null:
			_tree.error("Здесь враги не появляются сами.")
			return
		spawner.set_process(on)
		_tree.good("Враги %s." % ("появляются" if on else "больше не появляются"))
	return N.literal("spawner", "враги появляются сами или нет").then(
		N.literal("on").runs(func(_a: Dictionary) -> void: set_spawning.call(true)), [
		N.literal("off").runs(func(_a: Dictionary) -> void: set_spawning.call(false))])


## The map's threat step (GDD §6.2): shown, or set for the enemies that come from now on
## (their number, health, the crowd, the tempered share) and for every enemy alive but the
## mini-bosses (their number: late moves from step NelvarEnemy.LATE_FROM).
func _threat() -> NelvarConsoleNode:
	var set_step := func(a: Dictionary) -> void:
		var spawner := _spawner_node()
		if spawner == null:
			_tree.error("Здесь враги не появляются сами.")
			return
		if a.has("step"):
			spawner.threat = a["step"]
			for node in _scene_tree.get_nodes_in_group(&"enemies"):
				if node is NelvarEnemy and not node is NelvarMiniBoss:
					(node as NelvarEnemy).location_number = spawner.threat
		_tree.good("Ступень угрозы: %d; до %d врагов, раз в %s с; поздние приёмы %s." % [
			spawner.map_number(), spawner.current_max_alive(), _num(spawner.current_interval()),
			"открыты" if spawner.map_number() >= NelvarEnemy.LATE_FROM else "закрыты"])
	return N.literal("threat", "ступень угрозы карты (1–4): число, темп, здоровье врагов, поздние приёмы (с 3-й)").runs(set_step).then(
		N.integer("step", 1, NelvarThreat.STEPS).runs(set_step))


func _enemy_options() -> Array:
	var result := []
	for key: String in ENEMIES:
		result.append({"text": key, "hint": ENEMIES[key]["title"]})
	return result


func _kind_of(enemy: Node) -> String:
	for key: String in ENEMIES:
		if enemy.scene_file_path == ENEMIES[key]["scene"]:
			return key
	return ""


func _spawner_node() -> NelvarEnemySpawner:
	var scene := _scene_tree.current_scene
	if scene == null:
		return null
	for node in scene.find_children("*", "Node2D", true, false):
		if node is NelvarEnemySpawner:
			return node
	return null


# --- place, time, stats, run ---------------------------------------------------

func _tp() -> NelvarConsoleNode:
	return N.literal("tp", "переместиться к курсору или в точку").runs(func(_a: Dictionary) -> void:
		var player := _player()
		if player != null:
			_teleport(player, player.get_global_mouse_position())
	).then(N.number("x").then(N.number("y").runs(func(a: Dictionary) -> void:
		var player := _player()
		if player != null:
			_teleport(player, Vector2(a["x"], a["y"])))))


# No camera slide to the new place; dead or falling into the abyss, the player stays.
func _teleport(player: NelvarPlayer, point: Vector2) -> void:
	if not player.is_dead() and not player.is_falling():
		player.global_position = point
		player.velocity = Vector2.ZERO
		player.camera.reset_smoothing()
	_tree.good("Игрок в точке %s." % NelvarCommandTree.point(point))


func _timescale() -> NelvarConsoleNode:
	return N.literal("timescale", "скорость времени (1 — обычная)").then(
		N.number("scale", 0.05, 10.0).runs(func(a: Dictionary) -> void:
			Engine.time_scale = a["scale"]
			_tree.good("Скорость времени ×%s." % _num(Engine.time_scale))))


func _rejection_command() -> NelvarConsoleNode:
	return N.literal("rejection", "Отторжение: без числа — сейчас, с числом — шкала 0–100").runs(
		func(_a: Dictionary) -> void:
			var rejection := _rejection()
			if rejection == null:
				return
			if rejection.reject_now():
				_tree.good("Реальность отторгает Странника.")
			else:
				_tree.error("Отторжение уже идёт.")
	).then(N.number("percent", 0.0, NelvarRejectionState.FULL).runs(func(a: Dictionary) -> void:
		var rejection := _rejection()
		if rejection == null:
			return
		if not rejection.force_level(a["percent"]):
			_tree.error("Отторжение уже идёт.")
		elif rejection.phase == NelvarRejection.Phase.RUPTURE:
			_tree.good("Нетерпимость 100%%: реальность рвётся, Отторжение через %s с." % _num(
				rejection.RUPTURE_TIME - rejection.rupture_time))
		else:
			_tree.good("Нетерпимость %s%%." % _num(rejection.state.level))))


## The map's Rejection; null (and said) on a map without one.
func _rejection() -> NelvarRejection:
	# Untyped: NelvarLocation names GameFlow, which a test cannot compile against.
	var map = _scene_tree.root.get_node(^"GameFlow").location
	if map == null or map.rejection == null:
		_tree.error("Здесь нет Отторжения: оно идёт только на стихийных картах забега.")
		return null
	return map.rejection


func _stats() -> NelvarConsoleNode:
	return N.literal("stats", "характеристики, изменённые мутациями").runs(func(_a: Dictionary) -> void:
		_print_stats(false)
	).then(N.literal("all", "все характеристики").runs(func(_a: Dictionary) -> void:
		_print_stats(true)))


func _print_stats(everything: bool) -> void:
	var player := _player()
	if player == null:
		return
	var shown := 0
	for stat: StringName in NelvarStats.INFO:
		var base := player.stats.base(stat)
		var value := player.stats.value(stat)
		if not everything and is_equal_approx(base, value):
			continue
		var label: String = NelvarStats.INFO[stat]["label"]
		var line := String(stat) if label.is_empty() else "%s (%s)" % [stat, label]
		if is_equal_approx(base, value):
			line += ": %s" % _num(value)
		else:
			line += ": %s → %s" % [_num(base), _num(value)]
		_tree.info(line)
		shown += 1
	if shown == 0:
		_tree.info("Мутации ничего не изменили.")


func _restart() -> NelvarConsoleNode:
	return N.literal("restart", "начать забег заново").runs(func(_a: Dictionary) -> void:
		# A new run on this map; the change also resets the pause and /timescale.
		if not _scene_tree.root.get_node(^"GameFlow").restart():
			_tree.error("Перезапуск работает только на карте забега."))


# --- helpers -------------------------------------------------------------------

# The autoloads by path: a test cannot compile against their names.
func _mode() -> Node:
	return _scene_tree.root.get_node(^"GameMode")


func _flow() -> Node:
	return _scene_tree.root.get_node(^"GameFlow")


func _player() -> NelvarPlayer:
	var player := _scene_tree.get_first_node_in_group(&"player") as NelvarPlayer
	if player == null:
		_tree.error("Нет игрока: команда работает только в забеге.")
	return player


func _director(report: bool = true) -> NelvarMutationDirector:
	var player := _scene_tree.get_first_node_in_group(&"player") as NelvarPlayer
	var director: NelvarMutationDirector = null
	if player != null:
		director = player.get_node_or_null("Mutations") as NelvarMutationDirector
	if director == null and report:
		_tree.error("Нет мутаций: команда работает только в забеге.")
	return director


static func _num(value: float) -> String:
	return ("%.1f" % value).trim_suffix(".0")
