class_name StageDefinition
extends Resource
## A stage's palette and animated set dressing, independent of fighter code.

@export var stage_id: StringName = &"capital_plaza"
@export var display_name: String = "THE CAPITAL PLAZA"
@export var subtitle: String = "A NATION WATCHES"
@export var sky_top: Color = Color("101a3c")
@export var sky_bottom: Color = Color("e97956")
@export var far_color: Color = Color("26365e")
@export var ground_color: Color = Color("17243a")
@export var accent_color: Color = Color("ffc857")
@export var skyline_style: String = "capitol"
@export var background_layers: Array[StageLayerDefinition] = []
## Turn off when the imported layers already include a crowd and a floor.
@export var draw_procedural_foreground: bool = true

