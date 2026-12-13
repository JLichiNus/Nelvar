class_name NelvarFrostboundBody
extends NelvarSheetBody
## Тело Застывшего (frostbound.tscn, узел Body): элементаль из парящих кристаллов с клинками
## вместо рук и хвостом сияния, из объёмной модели (tools/gen_frostbound_sprites.py). Как играются анимации тела — NelvarSheetBody.
## Стоя — парит и покачивается; двигаясь — наклоняется туда, куда идёт относительно взгляда:
## вперёд (move), назад (move_b), вбок (move_l, move_r) — плавно, через кадры tilt (NelvarSheetBody).
## Атаки: Удар клинком правым и левым (slash_r, slash_l), Круговой разрез (spin — оборот с
## клинками в стороны), Скольжение (slide), Ледяная гробница (tomb: клинки вскинуты, затем
## выброшены вперёд); удар по нему — отдача (hurt), её прерывает любая атака. Смерть — свет
## глаз гаснет, кристаллы падают грудой (death).

## Анимация атаки с большим приоритетом не прерывается меньшей.
const ATTACK_PRIORITY := {
	&"hurt": 0, &"slash_r": 1, &"slash_l": 1, &"spin": 2, &"slide": 3, &"tomb": 4,
}
## Кадры и скорость каждой анимации — как в генераторе (FRAMES, FPS).
const FRAMES := {
	&"idle": 12, &"move": 12, &"move_b": 12, &"move_l": 12, &"move_r": 12,
	&"tilt": 4, &"tilt_b": 4, &"tilt_l": 4, &"tilt_r": 4,
	&"slash_r": 5, &"slash_l": 5, &"spin": 6, &"slide": 5, &"tomb": 6, &"hurt": 4, &"death": 12,
}
const FPS := {
	&"idle": 8.0, &"move": 10.0, &"move_b": 10.0, &"move_l": 10.0, &"move_r": 10.0,
	&"tilt": 1.0, &"tilt_b": 1.0, &"tilt_l": 1.0, &"tilt_r": 1.0,
	&"slash_r": 18.0, &"slash_l": 18.0, &"spin": 20.0, &"slide": 25.0, &"tomb": 18.0, &"hurt": 16.0,
	&"death": 10.0,
}
## Кадр на листе, пиксели.
const FRAME_SIZE := Vector2i(40, 40)
const SHEET_DIR := "res://player/frostbound/sprites/frostbound_%s.png"
## Эти атаки ускоряются вместе со скоростью атак.
const RATE_SCALED: Array[StringName] = [&"slash_r", &"slash_l", &"spin", &"tomb"]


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
