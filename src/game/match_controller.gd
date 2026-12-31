extends Node2D
## Match loop and presentation for solo CPU and local-versus modes.

const Fighter = preload("res://src/actors/fighter.gd")
const Catalog = preload("res://src/data/content_catalog.gd")
const VersusLabel = preload("res://content/title/versus.png")
const GAMEPAD_HELP := "STICK MOVE  A JUMP  B DUCK  X STRIKE"
## A held button moves through the roster: slowly at first, then fast.
const REPEAT_DELAY := 0.4
const REPEAT_SECONDS := 0.1
const FAST_REPEAT_AFTER := 1.5
const FAST_REPEAT_SECONDS := 0.03
const VERSUS_SECONDS := 2.6
const ROUND_SECONDS := 99.0
## The controls show this long at the start of a match.
const HELP_SECONDS := 8.0
const WALK_DEADZONE := 0.2
## The stick must tilt this far to count as a press, so walking does not duck or jump.
const PRESS_DEADZONE := 0.5
## The stage is dimmed behind the menus.
const PREVIEW_TINT := Color(0.5, 0.5, 0.62)

enum Screen { TITLE, SELECT, VERSUS, MATCH, CONGRATULATIONS, RESUME }

@onready var backdrop: StageBackdrop = $StageBackdrop
var fighters: Array[ExecutiveFighter] = []
var roster: Array[FighterDefinition] = []
var stage_ids: Array[StringName] = []
## The chosen stage. The backdrop follows when the art of the stage is here.
var stage_id: StringName
var art := ArtLoader.new()
var title_profiles: Array[FighterDefinition] = []
var elapsed := 0.0
var round_number := 1
var round_wins: Array[int] = [0, 0]
var round_seconds := ROUND_SECONDS
var round_finished := false
var match_over := false
## The solo run; null in local versus.
var run: GauntletRun
var run_over := false
var run_saved := true
var save := GauntletSave.new()
## The run that the resume screen offers.
var offered_run: GauntletRun
var run_random := RandomNumberGenerator.new()
var winner_text := ""
var announcer_text := "FIGHT!"
var announcer_time := 2.4
var screen := Screen.TITLE
var select_return_screen := Screen.TITLE
var versus_time := 0.0
var title: TitleSequence
var select_screen: SelectScreen
var hud: MatchHud
var congratulations: CongratulationsScreen
var resume: ResumeScreen
var players_ready: Array[bool] = [false, false]
var cpu_enabled := true
var selected_roster_indices := [0, 1]
var selection_backup_indices: Array = []
var selection_backup_stage: StringName
var selection_backup_cpu := true
var _announce_stage := false
var _key_was_down: Dictionary = {}
## Action to [seconds held, seconds until the next repeat].
var _held: Dictionary = {}

func _ready() -> void:
	backdrop.z_index = -10
	_register_controls()
	roster = Catalog.fighters()
	stage_ids = Catalog.stage_ids()
	if roster.size() < 2 or stage_ids.is_empty():
		push_error("Executive Disorder needs at least two fighter resources and one stage resource.")
		return
	var obama := _find_fighter(&"obama")
	var trump := _find_fighter(&"trump")
	selected_roster_indices[0] = roster.find(obama) if obama != null else 0
	selected_roster_indices[1] = roster.find(trump) if trump != null else mini(1, roster.size() - 1)
	title_profiles = [_selected_profile(0), _selected_profile(1)]
	_load_home_stage()
	_spawn_fighters()
	title = TitleSequence.new()
	title.z_index = 20
	add_child(title)
	title.setup(title_profiles[0], title_profiles[1], art)
	title.started.connect(_leave_title)
	select_screen = SelectScreen.new()
	add_child(select_screen)
	select_screen.setup(roster, art)
	hud = MatchHud.new()
	hud.z_index = 3
	hud.art = art
	add_child(hud)
	congratulations = CongratulationsScreen.new()
	add_child(congratulations)
	congratulations.setup(art)
	resume = ResumeScreen.new()
	add_child(resume)
	resume.setup(art)
	_show_screen(Screen.TITLE)
	_finish_art()

func _exit_tree() -> void:
	art.release()

func _process(delta: float) -> void:
	elapsed += delta
	art.poll()
	_apply_stage()
	match screen:
		Screen.TITLE:
			if _edge_action("ed_confirm"):
				title.confirm()
			else:
				title.step(delta)
		Screen.SELECT:
			_process_selection(delta)
			_update_select_status()
			select_screen.step(delta)
		Screen.VERSUS:
			versus_time = maxf(0.0, versus_time - delta)
			# The versus screen stays until the art of the match is here.
			if (versus_time <= 0.0 or _edge_action("ed_confirm")) and art.is_settled():
				begin_match()
		Screen.MATCH:
			if _fighters_requested():
				_open_selection(Screen.MATCH)
			else:
				_process_match(delta)
				_update_hud()
		Screen.CONGRATULATIONS:
			_process_congratulations(delta)
		Screen.RESUME:
			_process_resume()
	queue_redraw()

## Starts a fresh match at once, without the title, select, or versus screens.
func begin_match() -> void:
	_reset_match()
	_show_screen(Screen.MATCH)

func _show_screen(next: Screen) -> void:
	if next == Screen.MATCH:
		# Wait for this fight only; the art of the next one loads during it.
		art.keep(_fight_art())
		_finish_art()
	screen = next
	_request_art()
	_ignore_held_buttons()
	if title != null:
		title.visible = screen == Screen.TITLE
	if select_screen != null:
		select_screen.visible = screen == Screen.SELECT
	if hud != null:
		hud.visible = screen == Screen.MATCH
		_update_hud()
	if congratulations != null:
		congratulations.visible = screen == Screen.CONGRATULATIONS
	if resume != null:
		resume.visible = screen == Screen.RESUME
	backdrop.modulate = PREVIEW_TINT if screen in [Screen.SELECT, Screen.CONGRATULATIONS, Screen.RESUME] else Color.WHITE
	for fighter in fighters:
		fighter.visible = screen == Screen.MATCH

## A saved run comes before character select. One that is complete was closed
## before the player left the congratulations, so it shows them again.
func _leave_title() -> void:
	offered_run = save.load_run()
	if offered_run != null and not offered_run.reconcile(_roster_ids(), run_random):
		save.clear()
		offered_run = null
	if offered_run == null:
		_open_selection(Screen.TITLE)
		return
	selected_roster_indices[0] = roster.find(_find_fighter(offered_run.player))
	if offered_run.is_complete():
		_continue_run()
		return
	selected_roster_indices[1] = roster.find(_find_fighter(offered_run.remaining[0]))
	var footer := "%s  SELECT     ↑ / ↓  CHOOSE     %s  BACK" % (["A", "B"] if _has_gamepad(0) else ["ENTER", "ESC"])
	resume.open(_selected_profile(0), _selected_profile(1), _run_status(offered_run), footer)
	_show_stage(_home_stage_id())
	_show_screen(Screen.RESUME)

func _process_resume() -> void:
	# Read every button on each frame, so none of them looks newly pressed later.
	var confirmed := _edge_action("ed_confirm")
	var cancelled := _edge_action("ed_cancel")
	var moved := [_edge_action("ed_scroll_up"), _edge_action("ed_scroll_down")]
	if confirmed and resume.choice == ResumeScreen.Choice.CONTINUE:
		_continue_run()
	elif confirmed:
		_open_selection(Screen.TITLE)
	elif cancelled:
		title.skip_to_title()
		_show_screen(Screen.TITLE)
	elif moved.has(true):
		resume.change_choice()

func _continue_run() -> void:
	run = offered_run
	run_over = false
	cpu_enabled = true
	_save_run()
	if run.is_complete():
		_congratulate()
	else:
		_show_versus()

func _save_run() -> void:
	run_saved = save.store(run)
	if not run_saved:
		push_warning("The run could not be saved: %s" % save.path)

func _open_selection(return_screen: Screen) -> void:
	select_return_screen = return_screen
	selection_backup_indices = selected_roster_indices.duplicate()
	selection_backup_stage = stage_id
	selection_backup_cpu = cpu_enabled
	players_ready = [false, false]
	select_screen.open(selected_roster_indices)
	_show_stage(_home_stage_id())
	_update_select_status()
	_show_screen(Screen.SELECT)

## B ducks during a round, so it opens character select only after one.
func _fighters_requested() -> bool:
	# Read both on each frame, so a B held through the knockout is not a new press.
	var opened := _edge_action("ed_open_select")
	var cancelled := _edge_action("ed_cancel")
	return opened or (cancelled and round_finished)

func _process_match(delta: float) -> void:
	announcer_time = maxf(0.0, announcer_time - delta)
	if not round_finished:
		round_seconds = maxf(0.0, round_seconds - delta)
		if round_seconds <= 0.0:
			_finish_round(_time_winner())
	if _edge_action("ed_change_stage"):
		_load_stage(stage_ids[(stage_ids.find(stage_id) + 1) % stage_ids.size()])
	# In a run, a rematch would be a free retry.
	if _edge(KEY_R, "reset") and run == null:
		_reset_match()
	if _edge_action("ed_advance") and round_finished:
		if not match_over:
			_start_next_round()
		elif run == null:
			_reset_match()
		else:
			_advance_run()
			return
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
		Screen.VERSUS:
			_draw_versus_screen()
		Screen.MATCH:
			_draw_match()

func _draw_match() -> void:
	# This dims the stage only: the fighters and the display are drawn above it.
	if not winner_text.is_empty():
		draw_rect(Rect2(0, 0, 1280, 720), Color(0.015, 0.025, 0.06, 0.48))

func _update_hud() -> void:
	hud.fighters = fighters
	hud.round_wins = round_wins
	hud.round_number = round_number
	hud.clock_seconds = ceili(round_seconds)
	hud.second_is_cpu = cpu_enabled
	hud.announcement = announcer_text if announcer_time > 0.0 else ""
	hud.result = winner_text
	hud.prompt = "PRESS %s FOR %s" % ["START" if _has_gamepad(0) else "ENTER", _next_step()]
	hud.detail = _run_status(run) if match_over else ""
	hud.menu_keys = _match_menu_keys()
	for player_index in range(2):
		hud.special_hints[player_index] = _special_hint(player_index)
	var opening := round_number == 1 and round_seconds > ROUND_SECONDS - HELP_SECONDS
	hud.help_lines = _match_help() if opening else ([] as Array[String])
	hud.queue_redraw()

func _match_menu_keys() -> String:
	var keys := "B  FIGHTERS     RB  CHANGE STAGE" if _has_gamepad(0) else "C  FIGHTERS     F1  CHANGE STAGE"
	return keys if run != null else keys + "     R  REMATCH"

## What the advance button does after a round.
func _next_step() -> String:
	if not match_over:
		return "THE NEXT ROUND"
	if run == null:
		return "A REMATCH"
	if run_over:
		return "A NEW RUN"
	if run.is_complete():
		return "THE CELEBRATION"
	return "THE NEXT FIGHTER" if round_wins[0] > round_wins[1] else "ANOTHER TRY"

func _run_status(shown: GauntletRun) -> String:
	if shown == null:
		return ""
	var parts: Array[String] = ["%d OF %d BEATEN" % [shown.beaten.size(), shown.opponent_count()]]
	if not shown.is_complete():
		parts.append("%d %s LEFT" % [shown.continues, "CONTINUE" if shown.continues == 1 else "CONTINUES"])
	if not run_saved:
		parts.append("RUN NOT SAVED")
	return "     ".join(parts)

func _match_help() -> Array[String]:
	var lines: Array[String] = [GAMEPAD_HELP if _has_gamepad(0) else "A / D MOVE  W JUMP  S DUCK  F STRIKE"]
	if not cpu_enabled:
		lines[0] = "P1  " + lines[0]
		lines.append("P2  " + (GAMEPAD_HELP if _has_gamepad(1) else "← / → MOVE  ↑ JUMP  ↓ DUCK  K STRIKE"))
	return lines

## The signature move and its button; the CPU has no button to show.
func _special_hint(player_index: int) -> String:
	var move := fighters[player_index].definition.special_move
	if move == null or (player_index == 1 and cpu_enabled):
		return ""
	return "%s  %s" % ["Y" if _has_gamepad(player_index) else _special_key(player_index + 1), move.display_name]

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
	_add_menu_action("ed_p1_ready", KEY_F, 0, JOY_BUTTON_A)
	_add_menu_action("ed_p2_ready", KEY_K, 1, JOY_BUTTON_A)
	_add_joy_button("ed_p1_ready", 0, JOY_BUTTON_START)
	_add_joy_button("ed_p2_ready", 1, JOY_BUTTON_START)
	_add_key("ed_start_match", KEY_ENTER)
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
	_add_button_action("ed_scroll_up", KEY_UP, 0, JOY_BUTTON_DPAD_UP)
	_add_button_action("ed_scroll_down", KEY_DOWN, 0, JOY_BUTTON_DPAD_DOWN)
	_add_joy_axis("ed_scroll_up", 0, JOY_AXIS_LEFT_Y, -1.0)
	_add_joy_axis("ed_scroll_down", 0, JOY_AXIS_LEFT_Y, 1.0)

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
	_add_key(action, keycode)
	_add_joy_button(action, device, joy_button)

func _add_key(action: String, keycode: Key) -> void:
	_ensure_action(action)
	var key_event := InputEventKey.new()
	key_event.physical_keycode = keycode
	_add_event_if_missing(action, key_event)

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

## True on a press, and again and again while the button stays down.
func _repeat_action(action: String, delta: float) -> bool:
	if _edge_action(action):
		_held[action] = [0.0, REPEAT_DELAY]
		return true
	if not _key_was_down[action]:
		_held.erase(action)
	if not _held.has(action):
		return false
	var hold: Array = _held[action]
	hold[0] += delta
	hold[1] -= delta
	if hold[1] > 0.0:
		return false
	hold[1] = FAST_REPEAT_SECONDS if hold[0] > FAST_REPEAT_AFTER else REPEAT_SECONDS
	return true

## A button held across a change of screen or round must not act again there.
func _ignore_held_buttons() -> void:
	_held.clear()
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
	left.art = art
	left.z_index = 2
	add_child(left)
	left.setup(first, 1, Vector2(420, 594), 1.0)
	var right := Fighter.new() as ExecutiveFighter
	right.name = "PlayerTwo"
	right.art = art
	right.z_index = 2
	add_child(right)
	right.setup(second, 2, Vector2(860, 594), -1.0)
	left.knocked_out.connect(_on_knockout)
	right.knocked_out.connect(_on_knockout)
	fighters.append(left)
	fighters.append(right)

## The fighter on the right defends their home stage.
func _load_home_stage() -> void:
	_load_stage(_home_stage_id())

func _home_stage_id() -> StringName:
	return _selected_profile(1).home_stage_id

func _load_stage(wanted: StringName) -> void:
	_show_stage(wanted)
	_announce_stage = true
	_apply_stage()

func _show_stage(wanted: StringName) -> void:
	stage_id = wanted
	_announce_stage = false
	_request_art()
	_apply_stage()

## Changes the backdrop when the chosen stage is loaded; until then, the
## previous stage stays on screen.
func _apply_stage() -> void:
	var stage := art.stage(Catalog.stage_path(stage_id))
	if stage == null:
		return
	if backdrop.definition != stage:
		backdrop.definition = stage
		backdrop.queue_redraw()
	if _announce_stage:
		_announce_stage = false
		announcer_text = stage.display_name
		announcer_time = 1.65

## Names all the art that the current screen shows; the loader releases the rest.
func _request_art() -> void:
	var paths := _fight_art()
	if screen == Screen.TITLE:
		paths.clear()
		paths.append(Catalog.stage_path(stage_id))
		for profile in title_profiles:
			paths.append(profile.sprite_sheet_path)
	elif screen == Screen.SELECT:
		paths.append_array(select_screen.portrait_paths())
	elif screen == Screen.CONGRATULATIONS:
		paths.clear()
		paths.append_array([Catalog.stage_path(stage_id), _selected_profile(0).sprite_sheet_path])
		paths.append_array(congratulations.portrait_paths())
	elif screen == Screen.MATCH:
		var next := _next_opponent()
		if next != null:
			paths.append_array([next.sprite_sheet_path, next.portrait_path, Catalog.stage_path(next.home_stage_id)])
	art.keep(paths)

func _fight_art() -> Array[String]:
	var paths: Array[String] = [Catalog.stage_path(stage_id)]
	for player_index in range(2):
		var profile := _selected_profile(player_index)
		paths.append_array([profile.sprite_sheet_path, profile.portrait_path])
	return paths

## The opponent after the one on screen, or null.
func _next_opponent() -> FighterDefinition:
	if run == null:
		return null
	for fighter_id in run.remaining:
		if fighter_id != _selected_profile(1).fighter_id:
			return _find_fighter(fighter_id)
	return null

func _finish_art() -> void:
	art.finish()
	_apply_stage()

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
	round_seconds = ROUND_SECONDS
	_announce_stage = false
	announcer_text = "FIGHT!"
	announcer_time = 1.4
	_ignore_held_buttons()
	_spawn_fighters()

func _start_next_round() -> void:
	round_number += 1
	round_finished = false
	winner_text = ""
	round_seconds = ROUND_SECONDS
	announcer_text = "ROUND %d!" % round_number
	announcer_time = 1.4
	_ignore_held_buttons()
	_spawn_fighters()

func _finish_round(winner_index: int) -> void:
	if round_finished:
		return
	round_finished = true
	if winner_index < 0:
		winner_text = "ROUND %d: DRAW" % round_number
		return
	var winner := fighters[winner_index]
	winner.celebrating = true
	fighters[1 - winner_index].defeated = true
	round_wins[winner_index] += 1
	if round_wins[winner_index] >= MatchHud.WINS_NEEDED:
		match_over = true
		winner_text = "%s WINS THE MATCH!" % winner.definition.display_name
		if run != null:
			_record_run_result(winner_index == 0)
	else:
		winner_text = "%s TAKES ROUND %d!" % [winner.definition.display_name, round_number]

func _roster_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for profile in roster:
		ids.append(profile.fighter_id)
	return ids

func _start_run() -> void:
	run = GauntletRun.start(_selected_profile(0).fighter_id, _selected_profile(1).fighter_id, _roster_ids(), run_random)
	run_over = false
	_save_run()

func _record_run_result(won: bool) -> void:
	if won:
		run.record_win()
		if run.is_complete():
			winner_text = "ALL OPPONENTS BEATEN!"
	elif not run.record_loss():
		run_over = true
		winner_text = "GAME OVER"
		save.clear()
		return
	# Save a loss at once too: to close the game must not give the continue back.
	_save_run()

## After a match: the next opponent, the same one after a loss, or a new run.
func _advance_run() -> void:
	if run_over:
		_end_run()
		return
	if run.is_complete():
		_congratulate()
		return
	selected_roster_indices[1] = roster.find(_find_fighter(run.remaining[0]))
	_show_versus()

func _end_run() -> void:
	run = null
	save.clear()
	title.skip_to_title()
	_open_selection(Screen.TITLE)

## The winner goes home, and meets everyone they beat.
func _congratulate() -> void:
	var beaten: Array[FighterDefinition] = []
	for fighter_id in run.beaten:
		beaten.append(_find_fighter(fighter_id))
	var winner := _selected_profile(0)
	congratulations.open(winner, beaten)
	_show_stage(winner.home_stage_id)
	_show_screen(Screen.CONGRATULATIONS)

func _process_congratulations(delta: float) -> void:
	# Read both on each frame, so neither looks newly pressed later.
	var confirmed := _edge_action("ed_confirm")
	var cancelled := _edge_action("ed_cancel")
	if confirmed or cancelled:
		_end_run()
		return
	var footer := ("START" if _has_gamepad(0) else "ENTER") + "  NEW RUN"
	if congratulations.scrolls():
		footer += "     ↑ / ↓  SCROLL"
	if congratulations.step(delta, Input.get_axis("ed_scroll_up", "ed_scroll_down"), footer):
		_request_art()

func _show_versus() -> void:
	_load_home_stage()
	versus_time = VERSUS_SECONDS
	_show_screen(Screen.VERSUS)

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

func _process_selection(delta: float) -> void:
	if roster.is_empty():
		return
	if _repeat_action("ed_p1_select_prev", delta):
		_cycle_selection(0, -1)
	if _repeat_action("ed_p1_select_next", delta):
		_cycle_selection(0, 1)
	if _repeat_action("ed_p2_select_prev", delta):
		_cycle_selection(1, -1)
	if _repeat_action("ed_p2_select_next", delta):
		_cycle_selection(1, 1)
	var opponent_step := int(_repeat_action("ed_opponent_next", delta)) - int(_repeat_action("ed_opponent_prev", delta))
	if cpu_enabled and opponent_step != 0:
		_cycle_selection(1, opponent_step)
	if _edge_action("ed_toggle_mode"):
		cpu_enabled = not cpu_enabled
		players_ready = [false, false]
		_separate_solo_picks(1)
	if _selection_confirmed():
		if cpu_enabled:
			_start_run()
		else:
			run = null
		_show_versus()
	elif _edge_action("ed_cancel"):
		if players_ready.has(true):
			players_ready = [false, false]
			return
		if selection_backup_indices.size() == 2:
			selected_roster_indices = selection_backup_indices.duplicate()
			_show_stage(selection_backup_stage)
		if select_return_screen == Screen.TITLE:
			title.skip_to_title()
		else:
			cpu_enabled = selection_backup_cpu
		_show_screen(select_return_screen)

## One press starts a solo match. In local versus each player locks in, and
## Enter starts at once for two players who share the keyboard.
func _selection_confirmed() -> bool:
	# Read every button on each frame, so none of them looks newly pressed later.
	var confirmed := _edge_action("ed_confirm")
	var start_now := _edge_action("ed_start_match")
	var pressed := [_edge_action("ed_p1_ready"), _edge_action("ed_p2_ready")]
	if cpu_enabled:
		return confirmed
	for player_index in range(2):
		if pressed[player_index] and not players_ready[player_index]:
			players_ready[player_index] = true
			select_screen.play_ready()
	return start_now or not players_ready.has(false)

func _cycle_selection(player_index: int, direction: int) -> void:
	if players_ready[player_index]:
		return
	selected_roster_indices[player_index] = posmod(selected_roster_indices[player_index] + direction, roster.size())
	select_screen.change_pick(player_index, selected_roster_indices[player_index])
	if player_index == 1:
		_show_stage(_home_stage_id())
	else:
		_request_art()
	_separate_solo_picks(direction if player_index == 1 else 1)

## In a run the player does not fight their own fighter, so the CPU moves on.
func _separate_solo_picks(direction: int) -> void:
	if cpu_enabled and selected_roster_indices[0] == selected_roster_indices[1]:
		_cycle_selection(1, direction)

func _update_select_status() -> void:
	var labels: Array[String] = ["PLAYER 1", "CPU" if cpu_enabled else "PLAYER 2"]
	var hints: Array[String] = [_select_hint(0), _select_hint(1)]
	select_screen.set_status(labels, hints, players_ready, _select_footer(), backdrop.definition.display_name)

## The buttons that change and lock in one player's fighter.
func _select_hint(player_index: int) -> String:
	var hint := ("Q / E" if player_index == 0 else "U / O") + "  CHOOSE"
	if _has_gamepad(player_index):
		hint = "← / →  CHOOSE"
	elif player_index == 1 and cpu_enabled and _has_gamepad(0):
		hint = "↑ / ↓  CHOOSE"
	if cpu_enabled:
		return hint
	if players_ready[player_index]:
		return "LOCKED IN"
	var ready_key := "A" if _has_gamepad(player_index) else ("F" if player_index == 0 else "K")
	return "%s\n%s  READY" % [hint, ready_key]

func _select_footer() -> String:
	var gamepad := _has_gamepad(0)
	var parts: Array[String] = []
	if cpu_enabled:
		parts.append(("START" if gamepad else "ENTER") + ("  NEW RUN" if run != null or save.exists() else "  FIGHT"))
	elif not gamepad:
		parts.append("ENTER  FIGHT NOW")
	parts.append(("R3" if gamepad else "V") + ("  SWITCH TO 2 PLAYERS" if cpu_enabled else "  SWITCH TO CPU"))
	parts.append(("B" if gamepad else "ESC") + ("  UNLOCK" if players_ready.has(true) else "  BACK"))
	return "     ".join(parts)

func _selected_profile(player_index: int) -> FighterDefinition:
	if roster.is_empty():
		return null
	var index: int = posmod(selected_roster_indices[player_index], roster.size())
	return roster[index]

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
		_draw_roster_portrait(profile, Vector2.ZERO)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(center.x - 250, 545), profile.display_name, HORIZONTAL_ALIGNMENT_CENTER, 500, 52, Color(0.97, 0.98, 1))
		draw_string(font, Vector2(center.x - 250, 580), profile.title, HORIZONTAL_ALIGNMENT_CENTER, 500, 17, profile.accent_color.lightened(0.25))
	draw_line(Vector2(720, 0), Vector2(560, 720), Color(1, 0.83, 0.3), 8.0)
	draw_texture(VersusLabel, Vector2(640, 330) - VersusLabel.get_size() * 0.5)
	if run != null:
		_draw_center_label("FIGHT %d OF %d" % [run.beaten.size() + 1, run.opponent_count()], 60, 24, Color(1, 0.88, 0.52), 1.0)
	if backdrop.definition != null:
		_draw_center_label(backdrop.definition.display_name, 672, 24, Color(1, 0.88, 0.52), 1.0)

func _draw_roster_portrait(profile: FighterDefinition, center: Vector2) -> void:
	var portrait := art.texture(profile.portrait_path)
	if portrait != null:
		var frame := Rect2(center - Vector2(44, 44), Vector2(88, 88))
		draw_rect(frame, profile.accent_color.darkened(0.55))
		draw_texture_rect(portrait, frame, false)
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

func _on_knockout(fighter: ExecutiveFighter) -> void:
	var winner_index := 1 if fighter == fighters[0] else 0
	_finish_round(winner_index)
	announcer_time = 0.0

func _has_gamepad(player_index: int) -> bool:
	return Input.get_connected_joypads().has(player_index)

func _special_key(player: int) -> String:
	for event in InputMap.action_get_events("ed_p%d_special" % player):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode)
	return ""

func _draw_center_label(text: String, baseline: float, size: int, color: Color, scale: float) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var rect := Rect2(640.0 - width * scale / 2.0 - 28.0, baseline - size * scale - 18.0, width * scale + 56.0, size * scale + 34.0)
	draw_rect(rect, Color(0.025, 0.035, 0.07, 0.68))
	draw_string(font, Vector2(640.0 - width * scale / 2.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(float(size) * scale), color)

