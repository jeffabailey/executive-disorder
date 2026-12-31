class_name ResumeScreen
extends Node2D
## Offers the saved solo run. To continue is the first choice, so that a quick
## press does not lose a run.

enum Choice { CONTINUE, NEW_RUN }

const HEADING := "CONTINUE YOUR RUN?"
const HEADING_SIZE := 48
const HEADING_TOP := 60.0
const PORTRAIT_SIZE := 220.0
const PORTRAIT_X: Array[float] = [330.0, 730.0]
const PORTRAIT_TOP := 160.0
const CHOICE_LABELS: Array[String] = ["CONTINUE", "NEW RUN"]
const CHOICE_TOP := 560.0

var choice := Choice.CONTINUE
var _art: ArtLoader
var _profiles: Array[FighterDefinition] = []
var _status := ""
var _footer := ""

func setup(art: ArtLoader) -> void:
	_art = art
	add_child(PixelUi.heading(HEADING, HEADING_SIZE, HEADING_TOP))

func open(player: FighterDefinition, opponent: FighterDefinition, status: String, footer: String) -> void:
	_profiles = [player, opponent]
	_status = status
	_footer = footer
	choice = Choice.CONTINUE

func change_choice() -> void:
	choice = Choice.NEW_RUN if choice == Choice.CONTINUE else Choice.CONTINUE

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	if _profiles.is_empty():
		return
	PixelUi.logo_outline(self, HEADING, HEADING_TOP + PixelUi.PixelFont.get_ascent(HEADING_SIZE), HEADING_SIZE)
	PixelUi.text(self, "VS", Vector2(0, PORTRAIT_TOP + 128), 1280, HORIZONTAL_ALIGNMENT_CENTER, 48, PixelUi.GOLD)
	for side in range(2):
		_draw_fighter(side)
	PixelUi.text(self, _status, Vector2(40, 480), 1200, HORIZONTAL_ALIGNMENT_CENTER, 24, PixelUi.GOLD)
	for index in range(CHOICE_LABELS.size()):
		var chosen := index == choice
		var label := "> %s <" % CHOICE_LABELS[index] if chosen else CHOICE_LABELS[index]
		PixelUi.text(self, label, Vector2(0, CHOICE_TOP + index * 50), 1280, HORIZONTAL_ALIGNMENT_CENTER, 32, Color.WHITE if chosen else Color(0.6, 0.63, 0.75))
	PixelUi.footer(self, _footer)

func _draw_fighter(side: int) -> void:
	var profile := _profiles[side]
	var rect := Rect2(PORTRAIT_X[side], PORTRAIT_TOP, PORTRAIT_SIZE, PORTRAIT_SIZE)
	PixelUi.box(self, rect, PixelUi.PLAYER_COLORS[side])
	draw_rect(rect, profile.accent_color.darkened(0.55))
	var portrait := _art.texture(profile.portrait_path)
	if portrait != null:
		draw_texture_rect(portrait, rect, false)
	else:
		PixelUi.text(self, profile.portrait_tag, Vector2(rect.position.x, rect.get_center().y + 16), PORTRAIT_SIZE, HORIZONTAL_ALIGNMENT_CENTER, 48, Color.WHITE)
	PixelUi.text(self, profile.display_name, Vector2(rect.position.x - 60, rect.end.y + 44), PORTRAIT_SIZE + 120, HORIZONTAL_ALIGNMENT_CENTER, 24, Color.WHITE)
