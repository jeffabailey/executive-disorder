extends Node2D
## Match loop and presentation for solo CPU and local-versus modes.

const Fighter = preload("res://src/actors/fighter.gd")
const Catalog = preload("res://src/data/content_catalog.gd")
const VersusLabel = preload("res://content/title/versus.png")
const GAMEPAD_HELP := "STICK / D-PAD MOVE   A JUMP   B DUCK   X STRIKE   Y SPECIAL"
const VERSUS_SECONDS := 2.6
const WALK_DEADZONE := 0.2
## The stick must tilt this far to count as a press, so walking does not duck or jump.
const PRESS_DEADZONE := 0.5

enum Screen { TITLE, SELECT, VERSUS, MATCH }

@onready var backdrop: StageBackdrop = $StageBackdrop
var fighters: Array[ExecutiveFighter] = []
var roster: Array[FighterDefinition] = []
var stages: Array[StageDefinition] = []
var stage_index := 0
var elapsed := 0.0
var round_number := 1
var round_wins: Array[int] = [0, 0]
var round_seconds := 99.0
var round_finished := false
var match_over := false
var winner_text := ""
var announcer_text := "FIGHT!"
var announcer_time := 2.4
var screen := Screen.TITLE
var select_return_screen := Screen.TITLE
var versus_time := 0.0
var title: TitleSequence
var cpu_enabled := true
var selected_roster_indices := [0, 1]
var selection_backup_indices: Array = []
var _key_was_down: Dictionary = {}

func _ready() -> void:
	backdrop.z_index = -10
	_register_controls()
	roster = Catalog.fighters()
	stages = Catalog.stages()
	if roster.size() < 2 or stages.is_empty():
		push_error("Executive Disorder needs at least two fighter resources and one stage resource.")
		return
	var obama := _find_fighter(&"obama")
	var trump := _find_fighter(&"trump")
	selected_roster_indices[0] = roster.find(obama) if obama != null else 0
	selected_roster_indices[1] = roster.find(trump) if trump != null else mini(1, roster.size() - 1)
	_load_home_stage()
	_spawn_fighters()
	title = TitleSequence.new()
	title.z_index = 20
	add_child(title)
	title.setup(_selected_profile(0), _selected_profile(1))
	title.started.connect(_open_selection.bind(Screen.TITLE))
	_show_screen(Screen.TITLE)

func _process(delta: float) -> void:
	elapsed += delta
	match screen:
		Screen.TITLE:
			if _edge_action("ed_confirm"):
				title.confirm()
			else:
				title.step(delta)
		Screen.SELECT:
			_process_selection()
		Screen.VERSUS:
			versus_time = maxf(0.0, versus_time - delta)
			if versus_time <= 0.0 or _edge_action("ed_confirm"):
				begin_match()
		Screen.MATCH:
			if _edge_action("ed_open_select"):
				_open_selection(Screen.MATCH)
			else:
				_process_match(delta)
	queue_redraw()

## Starts a fresh match at once, without the title, select, or versus screens.
func begin_match() -> void:
	_reset_match()
	_show_screen(Screen.MATCH)

func _show_screen(next: Screen) -> void:
	screen = next
	_ignore_held_buttons()
	if title != null:
		title.visible = screen == Screen.TITLE
	for fighter in fighters:
		fighter.visible = screen == Screen.MATCH

func _open_selection(return_screen: Screen) -> void:
	select_return_screen = return_screen
	selection_backup_indices = selected_roster_indices.duplicate()
	_show_screen(Screen.SELECT)

func _process_match(delta: float) -> void:
	announcer_time = maxf(0.0, announcer_time - delta)
	if not round_finished:
		round_seconds = maxf(0.0, round_seconds - delta)
		if round_seconds <= 0.0:
			_finish_round(_time_winner())
	if _edge_action("ed_change_stage"):
		_load_stage((stage_index + 1) % stages.size())
	if _edge(KEY_R, "reset"):
		_reset_match()
	if _edge_action("ed_advance") and round_finished:
		if match_over:
			_reset_match()
		else:
			_start_next_round()
	if fighters.size() == 2 and not round_finished:
		var p1 := _read_player_one()
		var p2 := _read_player_two()
		fighters[0].step(delta, p1.direction, p1.jump, p1.duck, p1.attack, p1.special, fighters[1])
		if not round_finished:
			fighters[1].step(delta, p2.direction, p2.jump, p2.duck, p2.attack, p2.special, fighters[0])
			_resolve_grounded_spacing()
	elif round_finished:
		for fighter in fighters:
			fighter.rest(delta)
	_update_backdrop_focus()

func _draw() -> void:
	match screen:
		Screen.SELECT:
			_draw_selection_screen()
		Screen.VERSUS:
			_draw_versus_screen()
		Screen.MATCH:
			_draw_match()

func _draw_match() -> void:
	_draw_header()
	_draw_health_bars()
	_draw_lower_panels()
	if announcer_time > 0.0 and not round_finished:
		var scale := 1.0 + (2.4 - announcer_time) * 0.035
		_draw_center_label(announcer_text, 356, 58, Color(1, 0.88, 0.52), scale)
	if not winner_text.is_empty():
		draw_rect(Rect2(0, 0, 1280, 720), Color(0.015, 0.025, 0.06, 0.48))
		_draw_center_label(winner_text, 345, 36, Color(1, 0.84, 0.49), 1.0)
		var prompt := "PRESS ENTER OR START TO RUN IT BACK" if match_over else "PRESS ENTER OR START FOR NEXT ROUND"
		_draw_center_label(prompt, 395, 16, Color(0.9, 0.93, 1), 1.0)

func _read_player_one() -> Dictionary:
	var direction := Input.get_axis("ed_p1_left", "ed_p1_right")
	return {
		"direction": direction,
		"jump": _edge_action("ed_p1_jump"),
		"duck": Input.is_action_pressed("ed_p1_duck"),
		"attack": _edge_action("ed_p1_attack"),
		"special": _edge_action("ed_p1_special"),
	}

func _read_player_two() -> Dictionary:
	if cpu_enabled:
		return _read_cpu_opponent()
	var direction := Input.get_axis("ed_p2_left", "ed_p2_right")
	return {
		"direction": direction,
		"jump": _edge_action("ed_p2_jump"),
		"duck": Input.is_action_pressed("ed_p2_duck"),
		"attack": _edge_action("ed_p2_attack"),
		"special": _edge_action("ed_p2_special"),
	}

func _register_controls() -> void:
	_register_player_controls(1, 0, KEY_A, KEY_D, KEY_W, KEY_S, KEY_F, KEY_G)
	_register_player_controls(2, 1, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_K, KEY_L)
	_add_menu_action("ed_p1_select_prev", KEY_Q, 0, JOY_BUTTON_LEFT_SHOULDER)
	_add_menu_action("ed_p1_select_next", KEY_E, 0, JOY_BUTTON_RIGHT_SHOULDER)
	_add_menu_action("ed_p2_select_prev", KEY_U, 1, JOY_BUTTON_LEFT_SHOULDER)
	_add_menu_action("ed_p2_select_next", KEY_O, 1, JOY_BUTTON_RIGHT_SHOULDER)
	_add_menu_action("ed_open_select", KEY_C, 0, JOY_BUTTON_BACK)
	_add_menu_action("ed_open_select", KEY_C, 1, JOY_BUTTON_BACK)
	_add_menu_action("ed_toggle_mode", KEY_V, 0, JOY_BUTTON_RIGHT_STICK)
	for device in range(2):
		_add_menu_action("ed_confirm", KEY_ENTER, device, JOY_BUTTON_START)
		_add_joy_button("ed_confirm", device, JOY_BUTTON_A)
		_add_menu_action("ed_cancel", KEY_ESCAPE, device, JOY_BUTTON_B)
		# Start only: a player still mashing A must not skip the round result.
		_add_menu_action("ed_advance", KEY_ENTER, device, JOY_BUTTON_START)
		_add_menu_action("ed_change_stage", KEY_F1, device, JOY_BUTTON_RIGHT_SHOULDER)
		var select_prefix := "ed_p%d_select_" % (device + 1)
		_add_joy_button(select_prefix + "prev", device, JOY_BUTTON_DPAD_LEFT)
		_add_joy_button(select_prefix + "next", device, JOY_BUTTON_DPAD_RIGHT)
		_add_joy_axis(select_prefix + "prev", device, JOY_AXIS_LEFT_X, -1.0)
		_add_joy_axis(select_prefix + "next", device, JOY_AXIS_LEFT_X, 1.0)
	_add_joy_button("ed_opponent_prev", 0, JOY_BUTTON_DPAD_UP)
	_add_joy_button("ed_opponent_next", 0, JOY_BUTTON_DPAD_DOWN)
	_add_joy_axis("ed_opponent_prev", 0, JOY_AXIS_LEFT_Y, -1.0)
	_add_joy_axis("ed_opponent_next", 0, JOY_AXIS_LEFT_Y, 1.0)

func _register_player_controls(player: int, device: int, left: Key, right: Key, jump: Key, duck: Key, attack: Key, special: Key) -> void:
	var action_prefix := "ed_p%d_" % player
	_add_axis_action(action_prefix + "left", left, device, JOY_AXIS_LEFT_X, -1.0)
	_add_axis_action(action_prefix + "right", right, device, JOY_AXIS_LEFT_X, 1.0)
	_add_button_action(action_prefix + "jump", jump, device, JOY_BUTTON_A)
	_add_button_action(action_prefix + "duck", duck, device, JOY_BUTTON_B)
	_add_button_action(action_prefix + "attack", attack, device, JOY_BUTTON_X)
	_add_button_action(action_prefix + "special", special, device, JOY_BUTTON_Y)
	_add_joy_button(action_prefix + "left", device, JOY_BUTTON_DPAD_LEFT)
	_add_joy_button(action_prefix + "right", device, JOY_BUTTON_DPAD_RIGHT)
	_add_joy_button(action_prefix + "jump", device, JOY_BUTTON_DPAD_UP)
	_add_joy_button(action_prefix + "duck", device, JOY_BUTTON_DPAD_DOWN)
	_add_joy_axis(action_prefix + "jump", device, JOY_AXIS_LEFT_Y, -1.0)
	_add_joy_axis(action_prefix + "duck", device, JOY_AXIS_LEFT_Y, 1.0)

func _add_button_action(action: String, keycode: Key, device: int, joy_button: JoyButton) -> void:
	_ensure_action(action)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	_add_event_if_missing(action, key_event)
	_add_joy_button(action, device, joy_button)

func _add_axis_action(action: String, keycode: Key, device: int, joy_axis: JoyAxis, axis_value: float) -> void:
	_ensure_action(action, WALK_DEADZONE)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	_add_event_if_missing(action, key_event)
	_add_joy_axis(action, device, joy_axis, axis_value)

func _add_joy_axis(action: String, device: int, joy_axis: JoyAxis, axis_value: float) -> void:
	_ensure_action(action)
	var motion := InputEventJoypadMotion.new()
	motion.device = device
	motion.axis = joy_axis
	motion.axis_value = axis_value
	_add_event_if_missing(action, motion)

func _add_menu_action(action: String, keycode: Key, device: int, joy_button: JoyButton) -> void:
	_add_button_action(action, keycode, device, joy_button)

func _add_joy_button(action: String, device: int, joy_button: JoyButton) -> void:
	_ensure_action(action)
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = joy_button
	_add_event_if_missing(action, event)

func _ensure_action(action: String, deadzone: float = PRESS_DEADZONE) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)

func _add_event_if_missing(action: String, event: InputEvent) -> void:
	for existing in InputMap.action_get_events(action):
		if _input_events_match(existing, event):
			return
	InputMap.action_add_event(action, event)

func _input_events_match(first: InputEvent, second: InputEvent) -> bool:
	if first.get_class() != second.get_class():
		return false
	if first is InputEventKey and second is InputEventKey:
		return first.physical_keycode == second.physical_keycode and first.keycode == second.keycode
	if first is InputEventJoypadButton and second is InputEventJoypadButton:
		return first.device == second.device and first.button_index == second.button_index
	if first is InputEventJoypadMotion and second is InputEventJoypadMotion:
		return first.device == second.device and first.axis == second.axis and is_equal_approx(first.axis_value, second.axis_value)
	return first.as_text() == second.as_text()

func _edge_action(action: String) -> bool:
	var down := Input.is_action_pressed(action)
	var was_down: bool = _key_was_down.get(action, false)
	_key_was_down[action] = down
	return down and not was_down

## A button held across a change of screen or round must not act again there.
func _ignore_held_buttons() -> void:
	for action in InputMap.get_actions():
		if action.begins_with("ed_"):
			_key_was_down[String(action)] = Input.is_action_pressed(action)

func _read_cpu_opponent() -> Dictionary:
	if fighters.size() < 2 or fighters[1].intro_time > 0.0:
		return {"direction": 0.0, "jump": false, "duck": false, "attack": false, "special": false}
	var cpu := fighters[1]
	var target := fighters[0]
	var distance := target.global_position.x - cpu.global_position.x
	var absolute_distance := absf(distance)
	var direction := signf(distance) if absolute_distance > 150.0 else 0.0
	var attack_window := sin(elapsed * 1.7 + 0.4) > 0.55
	var special_window := sin(elapsed * 0.71 - 1.7) > 0.86
	var jump_window := fposmod(elapsed + 0.3, 5.2) > 4.85
	return {
		"direction": direction,
		"jump": absolute_distance < 260.0 and jump_window,
		"duck": false,
		"attack": absolute_distance < 124.0 and attack_window,
		"special": absolute_distance < 470.0 and special_window,
	}

func _edge(keycode: Key, slot: String) -> bool:
	var down := Input.is_key_pressed(keycode)
	var was_down: bool = _key_was_down.get(slot, false)
	_key_was_down[slot] = down
	return down and not was_down

func _spawn_fighters() -> void:
	for fighter in fighters:
		if is_instance_valid(fighter):
			if fighter.get_parent() == self:
				remove_child(fighter)
			fighter.queue_free()
	fighters.clear()
	var first := _selected_profile(0)
	var second := _selected_profile(1)
	if first == null or second == null:
		push_error("The starter match requires at least two valid fighter resources.")
		return
	var left := Fighter.new() as ExecutiveFighter
	left.name = "PlayerOne"
	left.z_index = 2
	add_child(left)
	left.setup(first, 1, Vector2(420, 594), 1.0)
	var right := Fighter.new() as ExecutiveFighter
	right.name = "PlayerTwo"
	right.z_index = 2
	add_child(right)
	right.setup(second, 2, Vector2(860, 594), -1.0)
	left.knocked_out.connect(_on_knockout)
	right.knocked_out.connect(_on_knockout)
	fighters.append(left)
	fighters.append(right)

## The fighter on the right defends their home stage.
func _load_home_stage() -> void:
	_load_stage(maxi(0, stages.find(_selected_profile(1).home_stage)))

func _load_stage(index: int) -> void:
	if stages.is_empty():
		return
	stage_index = posmod(index, stages.size())
	backdrop.definition = stages[stage_index]
	backdrop.queue_redraw()
	announcer_text = backdrop.definition.display_name
	announcer_time = 1.65

func _find_fighter(fighter_id: StringName) -> FighterDefinition:
	for profile in roster:
		if profile.fighter_id == fighter_id:
			return profile
	return null

func _reset_match() -> void:
	round_wins = [0, 0]
	round_number = 1
	round_finished = false
	match_over = false
	winner_text = ""
	round_seconds = 99.0
	announcer_text = "FIGHT!"
	announcer_time = 1.4
	_ignore_held_buttons()
	_spawn_fighters()

func _start_next_round() -> void:
	round_number += 1
	round_finished = false
	winner_text = ""
	round_seconds = 99.0
	announcer_text = "ROUND %02d!" % round_number
	announcer_time = 1.4
	_ignore_held_buttons()
	_spawn_fighters()

func _finish_round(winner_index: int) -> void:
	if round_finished:
		return
	round_finished = true
	if winner_index < 0:
		winner_text = "ROUND %02d  ·  DRAW" % round_number
		return
	var winner := fighters[winner_index]
	winner.celebrating = true
	fighters[1 - winner_index].defeated = true
	round_wins[winner_index] += 1
	if round_wins[winner_index] >= 2:
		match_over = true
		winner_text = "%s WINS THE MATCH!" % winner.definition.display_name
	else:
		winner_text = "%s TAKES ROUND %02d!" % [winner.definition.display_name, round_number]

func _time_winner() -> int:
	if fighters.size() < 2:
		return -1
	if fighters[0].health > fighters[1].health:
		return 0
	if fighters[1].health > fighters[0].health:
		return 1
	return -1

func _update_backdrop_focus() -> void:
	if fighters.size() < 2:
		return
	var midpoint := (fighters[0].position.x + fighters[1].position.x) * 0.5
	backdrop.focus_target = clampf((midpoint - 640.0) / 580.0, -1.0, 1.0)

func _resolve_grounded_spacing() -> void:
	if fighters.size() < 2 or not fighters[0].grounded or not fighters[1].grounded:
		return
	var first_x := fighters[0].position.x
	var second_x := fighters[1].position.x
	if absf(second_x - first_x) >= 64.0:
		return
	var left_x := clampf((first_x + second_x) * 0.5 - 32.0, 60.0, 1156.0)
	if first_x <= second_x:
		fighters[0].position.x = left_x
		fighters[1].position.x = left_x + 64.0
	else:
		fighters[1].position.x = left_x
		fighters[0].position.x = left_x + 64.0

func _process_selection() -> void:
	if roster.is_empty():
		return
	if _edge_action("ed_p1_select_prev"):
		_cycle_selection(0, -1)
	if _edge_action("ed_p1_select_next"):
		_cycle_selection(0, 1)
	if _edge_action("ed_p2_select_prev"):
		_cycle_selection(1, -1)
	if _edge_action("ed_p2_select_next"):
		_cycle_selection(1, 1)
	var opponent_step := int(_edge_action("ed_opponent_next")) - int(_edge_action("ed_opponent_prev"))
	if cpu_enabled and opponent_step != 0:
		_cycle_selection(1, opponent_step)
	if _edge_action("ed_toggle_mode"):
		cpu_enabled = not cpu_enabled
	if _edge_action("ed_confirm"):
		_load_home_stage()
		versus_time = VERSUS_SECONDS
		_show_screen(Screen.VERSUS)
	elif _edge_action("ed_cancel"):
		if selection_backup_indices.size() == 2:
			selected_roster_indices = selection_backup_indices.duplicate()
		if select_return_screen == Screen.TITLE:
			title.skip_to_title()
		_show_screen(select_return_screen)

func _cycle_selection(player_index: int, direction: int) -> void:
	selected_roster_indices[player_index] = posmod(selected_roster_indices[player_index] + direction, roster.size())

func _selected_profile(player_index: int) -> FighterDefinition:
	if roster.is_empty():
		return null
	var index: int = posmod(selected_roster_indices[player_index], roster.size())
	return roster[index]

func _draw_selection_screen() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.012, 0.022, 0.052, 0.84))
	_draw_center_label("CHOOSE YOUR EXECUTIVE", 205, 31, Color(1, 0.83, 0.45), 1.0)
	for player_index in range(2):
		var profile := _selected_profile(player_index)
		if profile == null:
			continue
		var card_x := 170.0 if player_index == 0 else 700.0
		var accent := profile.accent_color
		draw_rect(Rect2(card_x, 253, 410, 247), Color(0.06, 0.09, 0.16, 0.96))
		draw_rect(Rect2(card_x, 253, 410, 4), accent)
		var font := ThemeDB.fallback_font
		var player_label := "PLAYER 1" if player_index == 0 else ("CPU OPPONENT" if cpu_enabled else "PLAYER 2")
		draw_string(font, Vector2(card_x + 28, 291), player_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.68, 0.77, 0.9))
		draw_string(font, Vector2(card_x + 28, 350), profile.display_name, HORIZONTAL_ALIGNMENT_LEFT, 270, 30, Color(0.97, 0.98, 1))
		draw_string(font, Vector2(card_x + 28, 379), profile.title, HORIZONTAL_ALIGNMENT_LEFT, 270, 11, accent)
		draw_string(font, Vector2(card_x + 28, 427), profile.special_move.display_name if profile.special_move != null else "NO SIGNATURE MOVE", HORIZONTAL_ALIGNMENT_LEFT, 270, 15, accent)
		draw_string(font, Vector2(card_x + 28, 460), "HOME STAGE  ·  %s" % profile.home_stage.display_name if profile.home_stage != null else "HOME STAGE  ·  TBD", HORIZONTAL_ALIGNMENT_LEFT, 270, 10, Color(0.78, 0.84, 0.94))
		draw_string(font, Vector2(card_x + 28, 486), "← / →  %d OF %d" % [selected_roster_indices[player_index] + 1, roster.size()], HORIZONTAL_ALIGNMENT_LEFT, 270, 10, Color(0.57, 0.68, 0.83))
		_draw_roster_portrait(profile, Vector2(card_x + 350, 370))
	var first_keys := "D-PAD  ← / →" if _has_gamepad(0) else "Q / E"
	var second_keys := "U / O"
	if _has_gamepad(1):
		second_keys = "D-PAD  ← / →"
	elif cpu_enabled and _has_gamepad(0):
		second_keys = "D-PAD  ↑ / ↓"
	_draw_center_label("P1  %s                   %s  %s" % [first_keys, "CPU" if cpu_enabled else "P2", second_keys], 553, 13, Color(0.9, 0.93, 0.98), 1.0)
	_draw_center_label("V / R3  %s       ENTER / START  FIGHT       B / ESC  RETURN" % ("CPU" if cpu_enabled else "LOCAL VS"), 595, 13, Color(0.9, 0.93, 0.98), 1.0)
	_draw_center_label("%d EXECUTIVES IN THE ROSTER" % roster.size(), 641, 10, Color(0.56, 0.68, 0.84), 1.0)

func _draw_versus_screen() -> void:
	var arrival := smoothstep(0.0, 1.0, (VERSUS_SECONDS - versus_time) / 0.35)
	var halves: Array[PackedVector2Array] = [
		PackedVector2Array([Vector2(0, 0), Vector2(720, 0), Vector2(560, 720), Vector2(0, 720)]),
		PackedVector2Array([Vector2(720, 0), Vector2(1280, 0), Vector2(1280, 720), Vector2(560, 720)]),
	]
	for player_index in range(2):
		var profile := _selected_profile(player_index)
		if profile == null:
			continue
		var side := -1.0 if player_index == 0 else 1.0
		draw_colored_polygon(halves[player_index], profile.accent_color.darkened(0.62))
		var center := Vector2(640.0 + side * lerpf(900.0, 350.0, arrival), 300)
		draw_set_transform(center, 0.0, Vector2(3.6, 3.6))
		_draw_roster_portrait(profile, Vector2.ZERO, false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(center.x - 250, 545), profile.display_name, HORIZONTAL_ALIGNMENT_CENTER, 500, 52, Color(0.97, 0.98, 1))
		draw_string(font, Vector2(center.x - 250, 580), profile.title, HORIZONTAL_ALIGNMENT_CENTER, 500, 17, profile.accent_color.lightened(0.25))
	draw_line(Vector2(720, 0), Vector2(560, 720), Color(1, 0.83, 0.3), 8.0)
	draw_texture(VersusLabel, Vector2(640, 330) - VersusLabel.get_size() * 0.5)
	if backdrop.definition != null:
		_draw_center_label(backdrop.definition.display_name, 672, 24, Color(1, 0.88, 0.52), 1.0)

func _draw_roster_portrait(profile: FighterDefinition, center: Vector2, show_tag: bool = true) -> void:
	if profile.portrait != null:
		var frame := Rect2(center - Vector2(44, 44), Vector2(88, 88))
		draw_rect(frame, profile.accent_color.darkened(0.55))
		draw_texture_rect(profile.portrait, frame, false)
		draw_rect(frame, profile.accent_color, false, 2.0)
		return
	draw_circle(center, 46.0, Color(profile.accent_color, 0.12))
	draw_circle(center, 37.0, Color(0.07, 0.1, 0.18))
	draw_rect(Rect2(center.x - 26, center.y + 3, 52, 39), profile.suit_color)
	draw_polygon(PackedVector2Array([center + Vector2(-11, 4), center + Vector2(0, 18), center + Vector2(11, 4), center + Vector2(6, 35), center + Vector2(-6, 35)]), PackedColorArray([Color(0.92, 0.92, 0.85)]))
	draw_polygon(PackedVector2Array([center + Vector2(-3, 16), center + Vector2(3, 16), center + Vector2(7, 34), center + Vector2(0, 40), center + Vector2(-7, 34)]), PackedColorArray([profile.tie_color]))
	draw_circle(center + Vector2(0, -13), 21.0, profile.skin_color)
	if profile.hair_style == "swept":
		draw_polygon(PackedVector2Array([center + Vector2(-20, -16), center + Vector2(-21, -32), center + Vector2(-4, -37), center + Vector2(3, -30), center + Vector2(22, -34), center + Vector2(18, -16)]), PackedColorArray([profile.hair_color]))
	elif profile.hair_style != "bald":
		draw_arc(center + Vector2(0, -13), 21, PI, TAU, 20, profile.hair_color, 8.0)
	if show_tag:
		draw_string(ThemeDB.fallback_font, center + Vector2(-22, 5), profile.portrait_tag, HORIZONTAL_ALIGNMENT_CENTER, 44, 10, Color(1, 1, 1, 0.82))

func _on_knockout(fighter: ExecutiveFighter) -> void:
	var winner_index := 1 if fighter == fighters[0] else 0
	_finish_round(winner_index)
	announcer_time = 0.0

func _draw_header() -> void:
	draw_rect(Rect2(0, 0, 1280, 122), Color(0.025, 0.035, 0.07, 0.87))
	draw_rect(Rect2(0, 118, 1280, 4), Color(0.91, 0.68, 0.32, 0.8))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(36, 38), "EXECUTIVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.9, 0.94, 1))
	draw_string(font, Vector2(36, 76), "DISORDER", HORIZONTAL_ALIGNMENT_LEFT, -1, 31, Color(1, 0.82, 0.42))
	draw_string(font, Vector2(36, 101), "THE PEOPLE'S ARENA", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.58, 0.68, 0.8))
	if fighters.size() == 2:
		_draw_nameplate(fighters[0], true)
		_draw_nameplate(fighters[1], false)
	var timer := "%02d" % ceili(round_seconds)
	draw_string(font, Vector2(610, 62), timer, HORIZONTAL_ALIGNMENT_CENTER, 60, 30, Color(1, 0.92, 0.72))
	draw_string(font, Vector2(585, 84), "ROUND %02d" % round_number, HORIZONTAL_ALIGNMENT_CENTER, 110, 10, Color(0.6, 0.7, 0.85))
	draw_string(font, Vector2(1062, 38), "F1 / RB  CHANGE SCENE", HORIZONTAL_ALIGNMENT_RIGHT, 180, 11, Color(0.73, 0.81, 0.92))
	draw_string(font, Vector2(1062, 57), "R  REMATCH    C / BACK  FIGHTERS", HORIZONTAL_ALIGNMENT_RIGHT, 180, 11, Color(0.73, 0.81, 0.92))
	if backdrop.definition != null:
		draw_string(font, Vector2(640, 107), backdrop.definition.display_name, HORIZONTAL_ALIGNMENT_CENTER, 340, 10, Color(0.96, 0.75, 0.41))

func _draw_nameplate(fighter: ExecutiveFighter, is_left: bool) -> void:
	var font := ThemeDB.fallback_font
	var name_x := 252.0 if is_left else 848.0
	var align := HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	draw_string(font, Vector2(name_x, 41), fighter.definition.display_name, align, 180, 19, Color(0.96, 0.97, 1))
	var title := fighter.definition.title
	if fighter.player_number == 2 and cpu_enabled:
		title = "CPU  ·  " + title
	draw_string(font, Vector2(name_x, 58), title, align, 180, 8, fighter.definition.accent_color)
	draw_string(font, Vector2(name_x, 105), "ROUND WINS  %d" % round_wins[fighter.player_number - 1], align, 180, 9, Color(0.75, 0.82, 0.94))

func _draw_health_bars() -> void:
	if fighters.size() != 2:
		return
	_draw_health_bar(fighters[0], Rect2(252, 68, 305, 23), true)
	_draw_health_bar(fighters[1], Rect2(723, 68, 305, 23), false)

func _draw_health_bar(fighter: ExecutiveFighter, rect: Rect2, from_left: bool) -> void:
	draw_rect(rect, Color(0.02, 0.025, 0.05, 0.94))
	var ratio := float(fighter.health) / float(fighter.definition.max_health)
	var width := (rect.size.x - 6.0) * ratio
	var bar_rect := Rect2(rect.position.x + 3, rect.position.y + 3, width, rect.size.y - 6)
	if not from_left:
		bar_rect.position.x = rect.end.x - 3.0 - width
	var bar_color := Color(0.23, 0.84, 0.65).lerp(Color(0.97, 0.32, 0.25), 1.0 - ratio)
	draw_rect(bar_rect, bar_color)
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 2), Color(1, 1, 1, 0.18))

func _draw_lower_panels() -> void:
	draw_rect(Rect2(0, 632, 1280, 88), Color(0.025, 0.035, 0.07, 0.89))
	draw_rect(Rect2(0, 632, 1280, 2), Color(0.91, 0.68, 0.32, 0.55))
	if fighters.size() != 2:
		return
	_draw_move_card(fighters[0], 35, true)
	_draw_move_card(fighters[1], 1245, false)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(390, 660), "P1  " + (GAMEPAD_HELP if _has_gamepad(0) else "A / D MOVE   W JUMP   S DUCK   F STRIKE   G SPECIAL"), HORIZONTAL_ALIGNMENT_CENTER, 500, 10, Color(0.82, 0.87, 0.95))
	var player_two_controls := "P2  " + (GAMEPAD_HELP if _has_gamepad(1) else "← / → MOVE   ↑ JUMP   ↓ DUCK   K STRIKE   L SPECIAL")
	if cpu_enabled:
		player_two_controls = "CPU OPPONENT  ·  V / R3 IN CHARACTER SELECT FOR LOCAL VS"
	draw_string(font, Vector2(315, 682), player_two_controls, HORIZONTAL_ALIGNMENT_CENTER, 650, 10, Color(0.82, 0.87, 0.95))
	draw_string(font, Vector2(390, 704), "A satirical cabinet brawler. Keep it civil. Keep it moving.", HORIZONTAL_ALIGNMENT_CENTER, 500, 9, Color(0.48, 0.58, 0.72))

func _has_gamepad(player_index: int) -> bool:
	return Input.get_connected_joypads().has(player_index)

func _special_key(player: int) -> String:
	for event in InputMap.action_get_events("ed_p%d_special" % player):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode)
	return ""

func _draw_move_card(fighter: ExecutiveFighter, x: float, is_left: bool) -> void:
	var move := fighter.definition.special_move
	var align := HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	var start_x := x if is_left else x - 250.0
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(start_x, 661), move.display_name if move != null else "SIGNATURE MOVE", align, 250, 14, fighter.definition.accent_color)
	var hint := _special_key(fighter.player_number)
	if _has_gamepad(fighter.player_number - 1) and not (fighter.player_number == 2 and cpu_enabled):
		hint = "Y"
	draw_string(font, Vector2(start_x, 684), "SPECIAL  [%s]" % hint, align, 250, 10, Color(0.79, 0.85, 0.95))

func _draw_center_label(text: String, baseline: float, size: int, color: Color, scale: float) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var rect := Rect2(640.0 - width * scale / 2.0 - 28.0, baseline - size * scale - 18.0, width * scale + 56.0, size * scale + 34.0)
	draw_rect(rect, Color(0.025, 0.035, 0.07, 0.68))
	draw_string(font, Vector2(640.0 - width * scale / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(float(size) * scale), color)

