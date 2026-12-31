class_name FighterDefinition
extends Resource
## Content-only character profile. Add another .tres file to grow the roster.
## The file name must be the fighter ID. Name the art here and do not link it:
## a linked texture or stage would load with the catalog, for each fighter.

@export var fighter_id: StringName = &"fighter"
@export var display_name: String = "New Fighter"
@export var title: String = "THE PEOPLE'S CHAMPION"
## Optional pixel art: a 4x6 sheet of 480x420 cells in ExecutiveFighter.Pose
## order, facing right. Without it the fighter is drawn from the palette below.
@export_file("*.png") var sprite_sheet_path: String = ""
@export_file("*.png") var portrait_path: String = ""
@export var suit_color: Color = Color(0.12, 0.2, 0.34)
@export var accent_color: Color = Color(0.25, 0.72, 0.95)
@export var skin_color: Color = Color(0.7, 0.45, 0.32)
@export_enum("close_crop", "swept", "curly", "long", "mohawk", "bald") var hair_style: String = "close_crop"
@export var hair_color: Color = Color("242329")
@export var tie_color: Color = Color(0.25, 0.72, 0.95)
@export_enum("none", "glasses", "sunglasses") var eyewear: String = "none"
@export_enum("none", "mustache", "short_beard", "full_beard") var facial_hair: String = "none"
@export_enum("none", "cap", "turban", "crown", "helmet") var headwear_style: String = "none"
@export var headwear_color: Color = Color("d7ab46")
@export_range(0.85, 1.2, 0.01) var body_width_scale: float = 1.0
@export var portrait_tag: String = "ED"
@export var max_health: int = 100
@export var walk_speed: float = 245.0
@export var jump_velocity: float = 520.0
@export var basic_damage: int = 8
@export var special_move: SpecialMoveDefinition
## The name of a file in content/stages, without .tres.
@export var home_stage_id: StringName = &""

