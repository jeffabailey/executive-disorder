class_name MatchHud
extends Node2D
## Draws the match display: health, clock, round wins, announcements, and the
## round result. The match controller owns the match and fills in these fields.

const BAR_SIZE := Vector2(440, 28)
const BAR_X: Array[float] = [112.0, 728.0]
const BAR_TOP := 28.0
const PORTRAIT_X: Array[float] = [24.0, 1192.0]
const PORTRAIT_SIZE := 64.0
const CLOCK_X := 580.0
const CLOCK_WIDTH := 120.0
const LOW_CLOCK_SECONDS := 10
const WINS_NEEDED := 2
const PIP_SIZE := 18.0
const BANNER_SIZE := 44
const BANNER_BASELINE := 250.0
const HELP_BASELINE := 640.0

var art: ArtLoader
var fighters: Array[ExecutiveFighter] = []
var round_wins: Array[int] = [0, 0]
var round_number := 1
var clock_seconds := 0
var second_is_cpu := true
var announcement := ""
var result := ""
var prompt := ""
## A second line under the result, for the progress of a solo run.
var detail := ""
var menu_keys := ""
var special_hints: Array[String] = ["", ""]
var help_lines: Array[String] = []

func _draw() -> void:
	if fighters.size() != 2:
		return
	_draw_clock()
	for player in range(2):
		_draw_player(player)
	if not result.is_empty():
		_draw_banner(result)
		if Time.get_ticks_msec() % 1000 < 700:
			PixelUi.text(self, prompt, Vector2(0, BANNER_BASELINE + 54), 1280, HORIZONTAL_ALIGNMENT_CENTER, 24, Color.WHITE)
		if not detail.is_empty():
			draw_rect(Rect2(0, BANNER_BASELINE + 64, 1280, 40), PixelUi.PANEL)
		PixelUi.text(self, detail, Vector2(0, BANNER_BASELINE + 94), 1280, HORIZONTAL_ALIGNMENT_CENTER, 24, PixelUi.GOLD)
		PixelUi.footer(self, menu_keys)
		return
	if not announcement.is_empty():
		_draw_banner(announcement)
	for player in range(2):
		PixelUi.text(self, special_hints[player], Vector2(24.0 if player == 0 else 816.0, 704), 440, _align(player), PixelUi.TEXT_SIZE, PixelUi.GOLD)
	for line in range(help_lines.size()):
		PixelUi.text(self, help_lines[line], Vector2(24, HELP_BASELINE + line * 26), 1232, HORIZONTAL_ALIGNMENT_CENTER, PixelUi.TEXT_SIZE, Color.WHITE)

func _align(player: int) -> HorizontalAlignment:
	return HORIZONTAL_ALIGNMENT_LEFT if player == 0 else HORIZONTAL_ALIGNMENT_RIGHT

func _draw_clock() -> void:
	var color := PixelUi.PLAYER_COLORS[1] if clock_seconds <= LOW_CLOCK_SECONDS else PixelUi.GOLD
	PixelUi.text(self, "%02d" % clock_seconds, Vector2(CLOCK_X, 72), CLOCK_WIDTH, HORIZONTAL_ALIGNMENT_CENTER, 48, color)
	PixelUi.text(self, "ROUND %d" % round_number, Vector2(CLOCK_X - 20, 100), CLOCK_WIDTH + 40, HORIZONTAL_ALIGNMENT_CENTER, PixelUi.TEXT_SIZE, Color.WHITE)

func _draw_player(player: int) -> void:
	var fighter := fighters[player]
	var profile := fighter.definition
	var portrait := Rect2(PORTRAIT_X[player], BAR_TOP, PORTRAIT_SIZE, PORTRAIT_SIZE)
	PixelUi.box(self, portrait, PixelUi.PLAYER_COLORS[player])
	draw_rect(portrait, profile.accent_color.darkened(0.55))
	var picture := art.texture(profile.portrait_path)
	if picture != null:
		draw_texture_rect(picture, portrait, false)
	else:
		PixelUi.text(self, profile.portrait_tag, Vector2(portrait.position.x, 70), PORTRAIT_SIZE, HORIZONTAL_ALIGNMENT_CENTER, 24, Color.WHITE)
	_draw_health(fighter, player)
	var label := profile.display_name
	if player == 1 and second_is_cpu:
		label = "CPU " + label
	var pips_width := WINS_NEEDED * (PIP_SIZE + 10.0)
	var name_x := BAR_X[player] if player == 0 else BAR_X[player] + pips_width
	PixelUi.text(self, label, Vector2(name_x, 94), BAR_SIZE.x - pips_width, _align(player), 24, Color.WHITE)
	_draw_round_wins(player)

## Both bars drain toward the clock's far side, so the full end stays outermost.
func _draw_health(fighter: ExecutiveFighter, player: int) -> void:
	var bar := Rect2(Vector2(BAR_X[player], BAR_TOP), BAR_SIZE)
	PixelUi.box(self, bar, Color.WHITE)
	draw_rect(bar, Color("5c1020"))
	var ratio := clampf(float(fighter.health) / fighter.definition.max_health, 0.0, 1.0)
	var filled := Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y))
	if player == 1:
		filled.position.x = bar.end.x - filled.size.x
	var color := Color("ff3b24").lerp(PixelUi.GOLD, ratio * 2.0) if ratio < 0.5 else PixelUi.GOLD.lerp(Color("3fe08a"), ratio * 2.0 - 1.0)
	draw_rect(filled, color)
	draw_rect(Rect2(filled.position, Vector2(filled.size.x, 8)), Color(1, 1, 1, 0.35))

func _draw_round_wins(player: int) -> void:
	for win in range(WINS_NEEDED):
		var offset := win * (PIP_SIZE + 10.0)
		var x := BAR_X[0] + BAR_SIZE.x - PIP_SIZE - offset if player == 0 else BAR_X[1] + offset
		var pip := Rect2(x, 75, PIP_SIZE, PIP_SIZE)
		draw_rect(pip.grow(4), Color.BLACK)
		draw_rect(pip, PixelUi.GOLD if win < round_wins[player] else Color(0.25, 0.28, 0.4))

func _draw_banner(words: String) -> void:
	PixelUi.logo_outline(self, words, BANNER_BASELINE, BANNER_SIZE)
	draw_string(PixelUi.PixelFont, Vector2(0, BANNER_BASELINE), words, HORIZONTAL_ALIGNMENT_CENTER, 1280, BANNER_SIZE, PixelUi.GOLD)
