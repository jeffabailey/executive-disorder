class_name SelectScreen
extends Node2D
## Draws character select: two large fighters, a strip of the roster, and the
## controls. The match controller owns the picks and passes them in.

const Fighter = preload("res://src/actors/fighter.gd")
const VersusLabel = preload("res://content/title/versus.png")
const HEADING := "CHOOSE YOUR EXECUTIVE"
const HEADING_SIZE := 40
const HEADING_TOP := 18.0
const NAME_SIZE := 32
const FIGHTER_X: Array[float] = [270.0, 1010.0]
const FIGHTER_FEET := 474.0
const FIGHTER_SCALE := 1.9
const CARD_X: Array[float] = [40.0, 800.0]
const CARD_SIZE := Vector2(440, 106)
const CARD_TOP := 482.0
const ROSTER_BOTTOM := 670.0
const TILE_SIZE := 72.0
const TILE_GAP := 12.0
## A larger roster scrolls in the strip, so the tiles keep their size.
const VISIBLE_TILES := 6
const COUNTER_BASELINE := 560.0
const SLIDE_SECONDS := 0.18
const SLIDE_DISTANCE := 160.0
const FLASH_SECONDS := 0.9
const PICK_TONE := 520.0
const READY_TONE := 880.0

var _roster: Array[FighterDefinition] = []
var _art: ArtLoader
var _picks: Array[int] = [-1, -1]
var _first_tile := 0
var _ready_players: Array[bool] = [false, false]
var _labels: Array[String] = ["", ""]
var _hints: Array[String] = ["", ""]
var _footer := ""
var _stage_name := ""
var _actors: Array[ExecutiveFighter] = [null, null]
var _since_change: Array[float] = [FLASH_SECONDS, FLASH_SECONDS]
var _sound := AudioStreamPlayer.new()
var _pick_sound := Tone.make(PICK_TONE)
var _ready_sound := Tone.make(READY_TONE)

func setup(roster: Array[FighterDefinition], art: ArtLoader) -> void:
	_roster = roster
	_art = art
	add_child(_sound)
	add_child(PixelUi.heading(HEADING, HEADING_SIZE, HEADING_TOP))

func _exit_tree() -> void:
	_sound.stop()
	_sound.stream = null

## Shows the current picks without the change feedback, for when the screen opens.
func open(picks: Array) -> void:
	for player in range(2):
		_show_fighter(player, picks[player])
		_since_change[player] = FLASH_SECONDS
	_follow(picks[1])
	_follow(picks[0])

func change_pick(player: int, roster_index: int) -> void:
	_show_fighter(player, roster_index)
	_follow(roster_index)
	_since_change[player] = 0.0
	_play(_pick_sound)

## The portraits in the strip, and one on each side.
func portrait_paths() -> Array[String]:
	var paths: Array[String] = []
	for index in range(maxi(0, _first_tile - 1), mini(_roster.size(), _last_tile() + 2)):
		paths.append(_roster[index].portrait_path)
	return paths

func play_ready() -> void:
	_play(_ready_sound)

func set_status(labels: Array[String], hints: Array[String], ready_players: Array[bool], footer: String, stage_name: String) -> void:
	_labels = labels
	_hints = hints
	_ready_players = ready_players
	_footer = footer
	_stage_name = stage_name

func step(delta: float) -> void:
	for player in range(2):
		_since_change[player] += delta
		var actor := _actors[player]
		if actor == null:
			continue
		actor.step(delta, 0.0, false, false, false, false, null)
		var remaining := 1.0 - smoothstep(0.0, 1.0, _since_change[player] / SLIDE_SECONDS)
		actor.position = Vector2(FIGHTER_X[player] + (_side(player) * SLIDE_DISTANCE * remaining), FIGHTER_FEET)
	queue_redraw()

func _side(player: int) -> float:
	return -1.0 if player == 0 else 1.0

func _show_fighter(player: int, roster_index: int) -> void:
	if _picks[player] == roster_index:
		return
	_picks[player] = roster_index
	if _actors[player] != null:
		_actors[player].free()
	var actor := Fighter.new() as ExecutiveFighter
	actor.art = _art
	actor.show_behind_parent = true
	actor.scale = Vector2.ONE * FIGHTER_SCALE
	add_child(actor)
	actor.setup(_roster[roster_index], player + 1, Vector2(FIGHTER_X[player], FIGHTER_FEET), -_side(player))
	actor.intro_time = 0.0
	_actors[player] = actor

func _play(sound: AudioStream) -> void:
	_sound.stream = sound
	_sound.play()

func _draw() -> void:
	if _picks.has(-1):
		return
	PixelUi.logo_outline(self, HEADING, HEADING_TOP + PixelUi.PixelFont.get_ascent(HEADING_SIZE), HEADING_SIZE)
	PixelUi.text(self, "STAGE: " + _stage_name, Vector2(0, 92), 1280, HORIZONTAL_ALIGNMENT_CENTER, PixelUi.TEXT_SIZE, Color.WHITE)
	var versus_size := VersusLabel.get_size() * 0.75
	draw_texture_rect(VersusLabel, Rect2(Vector2(640, 310) - versus_size * 0.5, versus_size), false)
	for player in range(2):
		_draw_card(player)
		_draw_feedback(player)
		_draw_hints(player)
	_draw_roster()
	PixelUi.footer(self, _footer)

func _draw_card(player: int) -> void:
	var profile := _roster[_picks[player]]
	var card := Rect2(Vector2(CARD_X[player], CARD_TOP), CARD_SIZE)
	PixelUi.box(self, card, PixelUi.PLAYER_COLORS[player])
	var align := HORIZONTAL_ALIGNMENT_LEFT if player == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var left := card.position + Vector2(16, 0)
	var width := card.size.x - 32.0
	PixelUi.text(self, _labels[player], Vector2(CARD_X[player], 146), CARD_SIZE.x, align, 24, PixelUi.PLAYER_COLORS[player])
	PixelUi.text(self, profile.display_name, left + Vector2(0, 46), width, align, NAME_SIZE, Color.WHITE)
	PixelUi.text(self, profile.title, left + Vector2(0, 70), width, align, PixelUi.TEXT_SIZE, profile.accent_color.lightened(0.3))
	PixelUi.text(self, _move_name(profile), left + Vector2(0, 95), width, align, PixelUi.TEXT_SIZE, PixelUi.GOLD)

func _draw_feedback(player: int) -> void:
	var center := Vector2(CARD_X[player], 400)
	if _ready_players[player]:
		PixelUi.text(self, "READY!", center, CARD_SIZE.x, HORIZONTAL_ALIGNMENT_CENTER, 48, PixelUi.GOLD)
	elif _since_change[player] < FLASH_SECONDS:
		var fade := minf(1.0, (FLASH_SECONDS - _since_change[player]) * 4.0)
		PixelUi.text(self, _move_name(_roster[_picks[player]]), center, CARD_SIZE.x, HORIZONTAL_ALIGNMENT_CENTER, 26, Color(PixelUi.GOLD, fade))

func _draw_hints(player: int) -> void:
	var align := HORIZONTAL_ALIGNMENT_LEFT if player == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	var lines := _hints[player].split("\n")
	for line in range(lines.size()):
		PixelUi.text(self, lines[line], Vector2(CARD_X[0] if player == 0 else 900.0, 630 + line * 28), 340, align, PixelUi.TEXT_SIZE, PixelUi.PLAYER_COLORS[player].lightened(0.45))

func _draw_roster() -> void:
	for index in range(_first_tile, _last_tile() + 1):
		var rect := _tile_rect(index)
		var profile := _roster[index]
		var portrait := _art.texture(profile.portrait_path)
		draw_rect(rect, profile.accent_color.darkened(0.55))
		if portrait != null:
			draw_texture_rect(portrait, rect, false)
		else:
			PixelUi.text(self, profile.portrait_tag, Vector2(rect.position.x, rect.get_center().y + 10), TILE_SIZE, HORIZONTAL_ALIGNMENT_CENTER, PixelUi.TEXT_SIZE, Color.WHITE)
		draw_rect(rect, Color(0, 0, 0, 0.8), false, 3.0)
	# Player 2's cursor sits inside Player 1's, so both show on a shared pick.
	for player in range(2):
		if _picks[player] >= _first_tile and _picks[player] <= _last_tile():
			draw_rect(_tile_rect(_picks[player]).grow(3.0 if player == 0 else -3.0), PixelUi.PLAYER_COLORS[player], false, 6.0)
		else:
			_draw_edge_marker(player)
		if _roster.size() > VISIBLE_TILES:
			PixelUi.text(self, "%d / %d" % [_picks[player] + 1, _roster.size()], Vector2(490, COUNTER_BASELINE + player * 26), 300, HORIZONTAL_ALIGNMENT_CENTER, PixelUi.TEXT_SIZE, PixelUi.PLAYER_COLORS[player].lightened(0.3))

## An arrow at the end of the strip, toward a cursor that is out of view.
func _draw_edge_marker(player: int) -> void:
	var before := _picks[player] < _first_tile
	var tile := _tile_rect(_first_tile if before else _last_tile())
	var base := tile.position.x - 5.0 if before else tile.end.x + 5.0
	var tip := base + (-12.0 if before else 12.0)
	var middle := tile.position.y + TILE_SIZE * (0.3 if player == 0 else 0.7)
	draw_colored_polygon(PackedVector2Array([Vector2(base, middle - 12), Vector2(tip, middle), Vector2(base, middle + 12)]), PixelUi.PLAYER_COLORS[player])

func _last_tile() -> int:
	return mini(_first_tile + VISIBLE_TILES, _roster.size()) - 1

func _tile_rect(index: int) -> Rect2:
	var count := mini(VISIBLE_TILES, _roster.size())
	var left := 640.0 - (count * (TILE_SIZE + TILE_GAP) - TILE_GAP) * 0.5
	return Rect2(left + (index - _first_tile) * (TILE_SIZE + TILE_GAP), ROSTER_BOTTOM - TILE_SIZE, TILE_SIZE, TILE_SIZE)

## Moves the strip as little as possible to show a pick and its neighbours.
func _follow(pick: int) -> void:
	_first_tile = clampi(_first_tile, pick - VISIBLE_TILES + 2, pick - 1)
	_first_tile = clampi(_first_tile, 0, maxi(0, _roster.size() - VISIBLE_TILES))

func _move_name(profile: FighterDefinition) -> String:
	return profile.special_move.display_name if profile.special_move != null else "NO SIGNATURE MOVE"
