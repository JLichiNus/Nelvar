class_name NelvarMutationCatalog
extends RefCounted
## Every mutation a Wanderer can get. Each one gains something and costs
## something; which side matters more depends on the version (see
## NelvarMutation.VERSION_WEIGHTS), so the same card is a gift for one
## version and a curse for another. A Wanderer is offered only the cards whose
## stats it reads (NelvarPlayer.can_mutate): Air's attacks and flight never come to
## the Soul Devourer or the Sculptor, the souls never come to Air, the Sculptor's and
## the Frostbound's abilities only to each of them.
##
## Values are for stage I; stage II doubles them.


static func all() -> Array[NelvarMutation]:
	var M := NelvarMutation
	var STATS := NelvarMutation.Layer.STATS
	var ABILITY := NelvarMutation.Layer.ABILITY
	var RULE := NelvarMutation.Layer.RULE
	var list: Array[NelvarMutation] = [
		# --- Body: plain trades of characteristics -------------------------
		M.create(&"light_body", "Лёгкое тело", STATS, [
			_pct(&"move_speed", 20), _pct(&"acceleration", 20), _pct(&"max_health", -20)]).described("Ты быстрее, но хрупче."),
		M.create(&"stone_skin", "Каменная кожа", STATS, [
			_pct(&"damage_taken", -20), _pct(&"move_speed", -12)]).described("Удары по тебе слабее, но ты медлительнее."),
		M.create(&"fury", "Ярость", STATS, [
			_pct(&"damage", 25), _pct(&"damage_taken", 25)]).described("Бьёшь сильнее, но и сам получаешь больше."),
		M.create(&"swelling", "Разбухание", STATS, [
			_pct(&"max_health", 40), _pct(&"acceleration", -40)]).described("Здоровья больше, но ты тяжело разгоняешься."),
		M.create(&"short_breath", "Частое дыхание", STATS, [
			_pct(&"primary_cooldown", -25), _pct(&"primary_spread", 150)]).described("Стреляешь чаще, но менее метко."),
		M.create(&"hunger", "Голод", STATS, [
			_flat(&"kill_heal", 3), _pct(&"max_health", -20)]).described("Убийства лечат, но здоровья меньше."),
		M.create(&"overgrowth", "Нарост", STATS, [
			_flat(&"regen", 1), _pct(&"damage", -15)]).described("Раны затягиваются сами, но урон ниже."),
		M.create(&"thick_blood", "Густая кровь", STATS, [
			_pct(&"invulnerability", 50), _pct(&"move_speed", -10)]).described("Дольше неуязвим после удара, но медлительнее."),
		M.create(&"restlessness", "Беспокойство", STATS, [
			_pct(&"adaptation_gain", 35), _pct(&"max_health", -12)]).described("Мутируешь быстрее, но здоровья меньше."),

		# --- Abilities: change how a skill works ---------------------------
		M.create(&"split_shot", "Расщепление", ABILITY, [
			_flat(&"primary_projectiles", 2), _pct(&"primary_damage", -40)]).described("Стреляешь веером, но каждый снаряд слабее."),
		M.create(&"piercing_wind", "Пронизывающий ветер", ABILITY, [
			_flat(&"projectile_pierce", 1), _pct(&"projectile_speed", -25)]).described("Снаряды пробивают врагов, но летят медленнее."),
		M.create(&"far_wave", "Дальняя волна", ABILITY, [
			_pct(&"wave_range", 60), _pct(&"wave_damage", -25)]).described("Волна бьёт дальше, но слабее."),
		M.create(&"broad_wave", "Широкая волна", ABILITY, [
			_pct(&"wave_size", 33), _pct(&"wave_cooldown", 35)]).described("Волна шире, но перезаряжается дольше."),
		M.create(&"long_flight", "Долгий полёт", ABILITY, [
			_pct(&"flight_duration", 50), _pct(&"flight_cooldown", 40)]).described("Летаешь дольше, но реже."),
		M.create(&"gust", "Порыв", ABILITY, [
			_pct(&"flight_speed", 30), _pct(&"flight_duration", -30)]).described("Полёт быстрее, но короче."),
		M.create(&"iron_grip", "Хватка", ABILITY, [
			_pct(&"compression_damage", 60), _pct(&"compression_cooldown", 40)]).described("Сжатие сильнее, но перезаряжается дольше."),
		M.create(&"long_reach", "Дальняя хватка", ABILITY, [
			_pct(&"compression_range", 60), _pct(&"compression_damage", -25)]).described("Сжатие дотягивается дальше, но слабее."),

		# --- Abilities of the Soul Devourer --------------------------------
		M.create(&"heavy_paw", "Тяжёлая лапа", ABILITY, [
			_pct(&"swipe_damage", 40), _pct(&"swipe_cooldown", 30)]).described("Взмах сильнее, но реже."),
		M.create(&"quick_claws", "Частые когти", ABILITY, [
			_pct(&"swipe_cooldown", -25), _pct(&"swipe_damage", -20)]).described("Взмахи чаще, но слабее."),
		M.create(&"far_brand", "Дальнее клеймо", ABILITY, [
			_pct(&"brand_range", 60), _pct(&"brand_damage", -25)]).described("Клеймо встаёт дальше, но слабее."),
		M.create(&"deep_brand", "Глубокое клеймо", ABILITY, [
			_pct(&"brand_damage", 50), _pct(&"brand_cooldown", 40)]).described("Клеймо сильнее, но перезаряжается дольше."),
		M.create(&"long_dash", "Долгий рывок", ABILITY, [
			_pct(&"dash_distance", 40), _pct(&"dash_cooldown", 35)]).described("Рывок дальше, но реже."),
		M.create(&"smoldering_trail", "Тлеющий след", ABILITY, [
			_pct(&"trail_damage", 80), _pct(&"dash_damage", -40)]).described("След жжёт сильнее, но сам рывок бьёт слабее."),
		M.create(&"wide_exodus", "Широкий исход", ABILITY, [
			_flat(&"exodus_rays", 10), _pct(&"exodus_cooldown", 30)]).described("Исход выпускает больше душ, но реже."),
		M.create(&"swift_exodus", "Скорый исход", ABILITY, [
			_pct(&"exodus_cooldown", -35), _pct(&"ray_damage", -25)]).described("Исход чаще, но лучи слабее."),

		# --- Abilities of the Sculptor -------------------------------------
		M.create(&"wide_swing", "Широкий замах", ABILITY, [
			_pct(&"hammer_reach", 30), _pct(&"hammer_damage", -20)]).described("Молот достаёт дальше, но бьёт слабее."),
		M.create(&"light_hammer", "Лёгкий молот", ABILITY, [
			_pct(&"hammer_cooldown", -25), _pct(&"hammer_damage", -20)]).described("Бьёшь молотом чаще, но слабее."),
		M.create(&"long_ridge", "Длинная гряда", ABILITY, [
			_pct(&"spikes_length", 50), _pct(&"spikes_damage", -25)]).described("Гряда длиннее, но слабее."),
		M.create(&"sharp_ridge", "Острая гряда", ABILITY, [
			_pct(&"spikes_damage", 50), _pct(&"spikes_cooldown", 40)]).described("Гряда сильнее, но перезаряжается дольше."),
		M.create(&"long_roots", "Длинные корни", ABILITY, [
			_pct(&"roots_length", 50), _pct(&"roots_cooldown", 40)]).described("Ряд корней длиннее, но растёт реже."),
		M.create(&"burning_roots", "Жгучие корни", ABILITY, [
			_pct(&"roots_damage", 80), _pct(&"roots_length", -30)]).described("Корни ранят сильнее, но ряд короче."),
		M.create(&"wide_palisade", "Широкий частокол", ABILITY, [
			_pct(&"palisade_radius", 30), _pct(&"palisade_cooldown", 30)]).described("Частокол шире, но реже."),
		M.create(&"swift_palisade", "Скорый частокол", ABILITY, [
			_pct(&"palisade_cooldown", -35), _pct(&"palisade_radius", -25)]).described("Частокол чаще, но уже."),

		# --- Abilities of the Frostbound -----------------------------------
		M.create(&"heavy_blades", "Тяжёлые клинки", ABILITY, [
			_pct(&"slash_damage", 40), _pct(&"slash_cooldown", 30)]).described("Клинки рубят сильнее, но реже."),
		M.create(&"long_blades", "Длинные клинки", ABILITY, [
			_pct(&"slash_reach", 30), _pct(&"slash_damage", -20)]).described("Клинки достают дальше, но слабее."),
		M.create(&"wide_spin", "Широкий разрез", ABILITY, [
			_pct(&"spin_radius", 35), _pct(&"spin_cooldown", 30)]).described("Круговой разрез шире, но реже."),
		M.create(&"swift_spin", "Скорый разрез", ABILITY, [
			_pct(&"spin_cooldown", -35), _pct(&"spin_damage", -25)]).described("Круговой разрез чаще, но слабее."),
		M.create(&"far_slide", "Дальнее скольжение", ABILITY, [
			_pct(&"slide_distance", 40), _pct(&"slide_cooldown", 30)]).described("Скользишь дальше, но реже."),
		M.create(&"quick_slide", "Частое скольжение", ABILITY, [
			_pct(&"slide_cooldown", -30), _pct(&"slide_distance", -25)]).described("Скользишь чаще, но ближе."),
		M.create(&"long_tomb", "Дальняя гробница", ABILITY, [
			_pct(&"tomb_range", 35), _pct(&"tomb_cooldown", 30)]).described("Гробница достаёт дальше, но реже."),
		M.create(&"swift_tomb", "Скорая гробница", ABILITY, [
			_pct(&"tomb_cooldown", -35), _pct(&"tomb_range", -25)]).described("Гробница чаще, но ближе."),
		M.create(&"deep_cold", "Глубокий холод", ABILITY, [
			_pct(&"freeze_time", 50), _pct(&"shatter_damage", -40)]).described("Враги дольше стоят замёрзшими, но раскол слабее."),
		M.create(&"brittle_ice", "Хрупкий лёд", ABILITY, [
			_pct(&"shatter_damage", 60), _pct(&"freeze_time", -35)]).described("Раскол сильнее, но враги быстрее оттаивают."),
		M.create(&"bitter_cold", "Лютый холод", ABILITY, [
			_pct(&"chill_power", 40), _pct(&"slash_damage", -25)]).described("Удары морозят сильнее, но клинки слабее."),

		# --- Rules: change what the player is used to ----------------------
		M.create(&"hollow_vortex", "Полый вихрь", RULE, [
			_pct(&"flight_cooldown", -50), _pct(&"flight_duration", 30),
			_flag(&"flight_unprotected")],
			[], ["В полёте тебя можно ранить"], 1).described("Летаешь часто и долго, но в полёте уязвим."),
		M.create(&"rooting", "Укоренение", RULE, [
			_flat(&"still_armor", 60), _flat(&"moving_vulnerability", 20)],
			["Стоя на месте: получаемый урон -60%"],
			["В движении: получаемый урон +20%"], 1).described("Крепок, пока стоишь; уязвим в движении."),
		M.create(&"storm_core", "Штормовое ядро", RULE, [
			_flat(&"air_damage", 60), _flat(&"ground_damage", -20)],
			["В полёте: урон +60%"], ["На земле: урон -20%"], 1).described("Сильнее в полёте, слабее на земле."),
		M.create(&"last_breath", "Последний вздох", RULE, [
			_flat(&"low_health_damage", 60), _flat(&"low_health_speed", 25),
			_pct(&"max_health", -15)],
			["Ниже 30% здоровья: урон +60%, скорость +25%"], [], 1).described("На грани смерти сильнее и быстрее, но здоровья меньше."),
		M.create(&"greed", "Алчность", RULE, [
			_pct(&"soul_power", 50), _pct(&"burnout_delay", -50)],
			[], ["Без ударов души гаснут через 3 с, а не 6"], 1).described("Души сильнее, но быстрее гаснут без ударов."),
		M.create(&"fragile_vessel", "Хрупкий сосуд", RULE, [
			_pct(&"soul_heal", 100), _flat(&"souls_lost", 1)],
			[], ["Удар по тебе вышибает 2 души, а не 1"], 1).described("Души лечат вдвое сильнее, но удар вышибает две."),

		# --- Colorless rules: no element wants them, no version picks them ----
		M.create(&"blood_price", "Кровавая цена", RULE, [_fixed(&"blood_price", 1.5)],
			["Способности без перезарядки"],
			["Каждое применение: {1.5} ОЗ за 1 с перезарядки"], 1) \
			.described("Способности без перезарядки, но каждая стоит здоровья.").without_color(),
		M.create(&"forsaken", "Отвергнутое", RULE, [_flag(&"forsake")],
			["Все мутации выбираешь ты"],
			["Две другие карты достаются врагам"], 1) \
			.described("Все мутации твои, но отвергнутые карты берут враги.").without_color(),
	]
	return list


static func _pct(stat: StringName, percent: float) -> Dictionary:
	return {"stat": stat, "percent": percent}


static func _flat(stat: StringName, amount: float) -> Dictionary:
	return {"stat": stat, "flat": amount}


static func _flag(stat: StringName) -> Dictionary:
	return {"stat": stat, "flat": 1.0, "fixed": true}


## A flat amount that stages do not multiply.
static func _fixed(stat: StringName, amount: float) -> Dictionary:
	return {"stat": stat, "flat": amount, "fixed": true}
