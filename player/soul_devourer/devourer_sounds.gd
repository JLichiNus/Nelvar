class_name NelvarDevourerSounds
extends Node
## Звуки Пожирателя душ (soul_devourer.tscn, узел Voice; tools/gen_sfx.py): огонь его атак
## и голоса душ. Узел называется не Sounds: так NelvarPlayer ищет звуки Вихря.
##
## Взмах — короткое «фшух» на каждый взмах и укус когтей, если он кого-то задел; Клеймо —
## шипение печати (взрыв звучит в мире, у печати: NelvarBrand); Рывок — вспышка и рёв;
## Исход — хор душ, слетающихся на замахе, и их вопль на выплеске; душа, выбитая ударом.
## Душа, влетевшая в грудь, звука не издаёт.

@onready var swipe: AudioStreamPlayer = $Swipe
@onready var swipe_hit: AudioStreamPlayer = $SwipeHit
@onready var brand_cast: AudioStreamPlayer = $BrandCast
@onready var dash: AudioStreamPlayer = $Dash
@onready var exodus_gather: AudioStreamPlayer = $ExodusGather
@onready var exodus_release: AudioStreamPlayer = $ExodusRelease
@onready var soul_lost: AudioStreamPlayer = $SoulLost


## Exodus went off: the gathering choir gives way to the release.
func release_exodus() -> void:
	exodus_gather.stop()
	exodus_release.play()


## Exodus was called off (death, leaving the map).
func cancel_exodus() -> void:
	exodus_gather.stop()
