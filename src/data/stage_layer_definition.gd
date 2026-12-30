class_name StageLayerDefinition
extends Resource
## One optional imported-art layer for a stage. Layers can scroll at different
## rates to create parallax without adding a new renderer branch.

@export var texture: Texture2D
@export var position: Vector2 = Vector2.ZERO
@export var scale: Vector2 = Vector2.ONE
@export var scroll_speed: Vector2 = Vector2.ZERO
@export var tint: Color = Color.WHITE
@export var repeat_horizontally: bool = true

