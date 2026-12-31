class_name CongratulationsScreen
extends Node2D
## The end of a solo run: the winner next to every fighter they beat. A roster
## that does not fit scrolls by itself, and only the rows near the view have art.

const Fighter = preload("res://src/actors/fighter.gd")
const HEADING := "CONGRATULATIONS!"
const HEADING_SIZE := 52
const HEADING_TOP := 24.0
const SUMMARY_BASELINE := 116.0
const WINNER_FEET := Vector2(180, 640)
const WINNER_SCALE := 1.9
const GRID := Rect2(360, 138, 890, 536)
const TILE_GAP := 14.0
const NAME_HEIGHT := 34.0
const MIN_COLUMNS := 3
const MAX_COLUMNS := 8
const SCROLL_DELAY := 2.0
const SCROLL_SPEED := 45.0
const MANUAL_SPEED := 600.0

var _art: ArtLoader
var _beaten: Array[FighterDefinition] = []
var _winner: ExecutiveFighter
var _grid := Control.new()
var _summary := ""
var _footer := ""
var _columns := MAX_COLUMNS
var _scroll := 0.0
var _wait := SCROLL_DELAY

func setup(art: ArtLoader) -> void:
	_art = art
	add_child(PixelUi.heading(HEADING, HEADING_SIZE, HEADING_TOP))
	_grid.position = GRID.position
	_grid.size = GRID.size
	_grid.clip_contents = true
	_grid.draw.connect(_draw_grid)
	add_child(_grid)

func open(winner: FighterDefinition, beaten: Array[FighterDefinition]) -> void:
	_beaten = beaten
	_summary = "%s BEAT ALL %d OPPONENTS!" % [winner.display_name, beaten.size()]
	_columns = _fitting_columns()
	_scroll = 0.0
	_wait = SCROLL_DELAY
	if _winner != null:
		_winner.free()
	_winner = Fighter.new() as ExecutiveFighter
	_winner.art = _art
	_winner.scale = Vector2.ONE * WINNER_SCALE
	add_child(_winner)
	_winner.setup(winner, 1, WINNER_FEET, 1.0)
	_winner.celebrating = true

## Scrolls by itself, or with `direction` (-1 up, 1 down). Returns true when
## other rows came near the view, so that their portraits must load.
func step(delta: float, direction: float, footer: String) -> bool:
	_footer = footer
	_winner.rest(delta)
	var before := _first_row()
	if scrolls():
		if direction != 0.0:
			_wait = SCROLL_DELAY
			_scroll += direction * MANUAL_SPEED * delta
		else:
			_wait = maxf(0.0, _wait - delta)
			if _wait == 0.0:
				_scroll += SCROLL_SPEED * delta
		_scroll = fposmod(_scroll, _loop_rows() * _row_height())
	queue_redraw()
	_grid.queue_redraw()
	return _first_row() != before

func scrolls() -> bool:
	return _rows() * _row_height() > GRID.size.y

## The portraits in view, and one row on each side.
func portrait_paths() -> Array[String]:
	var paths: Array[String] = []
	for row in range(_first_row() - 1, _last_row() + 2):
		for profile in _row_profiles(row):
			if not paths.has(profile.portrait_path):
				paths.append(profile.portrait_path)
	return paths

func _rows() -> int:
	return ceili(float(_beaten.size()) / _columns)

## A list that scrolls repeats after one empty row.
func _loop_rows() -> int:
	return _rows() + 1

func _cell_width() -> float:
	return GRID.size.x / _columns

func _row_height() -> float:
	return _cell_width() - TILE_GAP + NAME_HEIGHT

func _first_row() -> int:
	return floori(_scroll / _row_height())

func _last_row() -> int:
	return floori((_scroll + GRID.size.y) / _row_height())

func _row_profiles(row: int) -> Array[FighterDefinition]:
	var index := posmod(row, _loop_rows()) if scrolls() else row
	if index < 0 or index >= _rows():
		return []
	return _beaten.slice(index * _columns, (index + 1) * _columns)

## The largest portraits that fit without scrolling, or else the smallest.
func _fitting_columns() -> int:
	for columns in range(MIN_COLUMNS, MAX_COLUMNS):
		_columns = columns
		if not scrolls():
			return columns
	return MAX_COLUMNS

func _draw() -> void:
	PixelUi.logo_outline(self, HEADING, HEADING_TOP + PixelUi.PixelFont.get_ascent(HEADING_SIZE), HEADING_SIZE)
	PixelUi.text(self, _summary, Vector2(40, SUMMARY_BASELINE), 1200, HORIZONTAL_ALIGNMENT_CENTER, 24, Color.WHITE)
	PixelUi.footer(self, _footer)

func _draw_grid() -> void:
	var top := -_scroll if scrolls() else (GRID.size.y - _rows() * _row_height()) * 0.5
	var tile := _cell_width() - TILE_GAP
	for row in range(_first_row(), _last_row() + 1):
		var profiles := _row_profiles(row)
		var left := (GRID.size.x - profiles.size() * _cell_width() + TILE_GAP) * 0.5
		for column in range(profiles.size()):
			var corner := Vector2(left + column * _cell_width(), top + row * _row_height())
			_draw_beaten(profiles[column], Rect2(corner, Vector2(tile, tile)))

func _draw_beaten(profile: FighterDefinition, rect: Rect2) -> void:
	_grid.draw_rect(rect, profile.accent_color.darkened(0.55))
	var portrait := _art.texture(profile.portrait_path)
	if portrait != null:
		_grid.draw_texture_rect(portrait, rect, false)
	else:
		PixelUi.text(_grid, profile.portrait_tag, Vector2(rect.position.x, rect.get_center().y + 10), rect.size.x, HORIZONTAL_ALIGNMENT_CENTER, 24, Color.WHITE)
	_grid.draw_rect(rect.grow(-2.0), profile.accent_color, false, 4.0)
	PixelUi.text(_grid, profile.display_name, Vector2(rect.position.x, rect.end.y + 24), rect.size.x, HORIZONTAL_ALIGNMENT_CENTER, PixelUi.TEXT_SIZE, Color.WHITE)
