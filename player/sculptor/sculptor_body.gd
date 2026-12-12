class_name NelvarSculptorBody
extends NelvarSheetBody
## Тело Ваятеля (sculptor.tscn, узел Body): один спрайт — элементаль земли, глыбы на
## корнях, парящие над своей тенью (тень — в листах же), из объёмной модели
## (tools/gen_sculptor_sprites.py). Как играются анимации — NelvarSheetBody.
## Стоя — ожидание (сжат); двигаясь в любую сторону — ход (move): глыбы
## расходятся. Атаки: Молот (hammer), Гряда шипов (spikes), Корни (roots),
## стойка Частокола (palisade — держит последний кадр) и удар (palisade_release); удар по
## нему — отдача (hurt), её прерывает любая атака. Смерть — осыпается на землю грудой (death).

## Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"hurt": 0, &"hammer": 1, &"spikes": 2, &"roots": 2, &"palisade": 4, &"palisade_release": 4,
}
## Кадры и скорость каждой анимации — как в генераторе (FRAMES, FPS, LOOPS).
const FRAMES := {
	&"idle": 12, &"move": 12, &"hammer": 9, &"spikes": 7, &"roots": 6, &"palisade": 6,
	&"palisade_release": 6, &"hurt": 4, &"death": 12,
}
const FPS := {
	&"idle": 8.0, &"move": 10.0, &"hammer": 12.0, &"spikes": 12.0, &"roots": 14.0, &"palisade": 10.0,
	&"palisade_release": 14.0, &"hurt": 16.0, &"death": 10.0,
}
## Кадр на листе, пиксели.
const FRAME_SIZE := Vector2i(44, 48)
const SHEET_DIR := "res://player/sculptor/sprites/sculptor_%s.png"
## Эти атаки ускоряются вместе со скоростью атак; стойка длится сколько длится.
const RATE_SCALED: Array[StringName] = [&"hammer", &"spikes", &"roots"]
const HELD: Array[StringName] = [&"palisade"]


func sheet_path() -> String:
	return SHEET_DIR


func frame_size() -> Vector2i:
	return FRAME_SIZE


func frame_counts() -> Dictionary:
	return FRAMES


func frame_rates() -> Dictionary:
	return FPS


func attack_priority() -> Dictionary:
	return ATTACK_PRIORITY


func rate_scaled() -> Array[StringName]:
	return RATE_SCALED


func held_attacks() -> Array[StringName]:
	return HELD
