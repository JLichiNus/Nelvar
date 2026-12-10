class_name NelvarSculptorSounds
extends Node
## Звуки Ваятеля (sculptor.tscn, узел Voice; tools/gen_sfx.py): камень и дерево его атак.
## Узел называется не Sounds: так NelvarPlayer ищет звуки Вихря.
##
## Молот — тяжёлый взмах на замахе и удар, если он кого-то задел; Частокол — гул земли в
## стойке (шипы звучат в мире: NelvarPalisade).
## Гряда и Корни звучат в мире, у себя (NelvarSpikeRidge, NelvarRootRow).

@onready var hammer_swing: AudioStreamPlayer = $HammerSwing
@onready var hammer_hit: AudioStreamPlayer = $HammerHit
@onready var palisade_stance: AudioStreamPlayer = $PalisadeStance
