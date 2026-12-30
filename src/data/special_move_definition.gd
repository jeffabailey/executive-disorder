class_name SpecialMoveDefinition
extends Resource
## Tuning data for one fighter's signature move. Assign a Sound resource to
## `sound` to replace the built-in synthesized cue.

@export var move_id: StringName = &"signature"
@export var display_name: String = "Signature Move"
@export var input_hint: String = "SPECIAL"
@export_enum("projectile", "sweep") var attack_kind: String = "projectile"
@export_range(1, 100, 1) var damage: int = 22
@export_range(100.0, 900.0, 10.0) var speed: float = 520.0
@export_range(0.1, 2.0, 0.05) var cooldown: float = 0.8
@export var effect_color: Color = Color(0.35, 0.8, 1.0)
@export var sound: AudioStream

