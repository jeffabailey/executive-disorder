extends SceneTree
# Records a match against one fighter on that fighter's home stage, for one full loop of the stage.
# godot --path . --script <this file> --write-movie OUT/match.avi --fixed-fps 20 -- <fighter_id>
# Stage animations follow the real clock, so this holds each frame back to real time.
const FRAME_MSEC := 50  # one frame at --fixed-fps 20
const RECORDING_SAVE := "user://recording_gauntlet.json"
const MENU_LIMIT := 300  # frames allowed to reach the match

var main: Node
var wanted: StringName
var frame := 0
var started_msec := 0
var match_frame := 0
var last_frame := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Give one fighter id from content/fighters.")
		return
	wanted = StringName(args[0])
	main = load("res://scenes/main.tscn").instantiate()
	main.save.path = RECORDING_SAVE  # keep the player's own run
	root.add_child(main)

func _process(_delta: float) -> bool:
	if main == null:
		return true
	frame += 1
	if frame == 1:
		started_msec = Time.get_ticks_msec()
	OS.delay_msec(maxi(0, started_msec + frame * FRAME_MSEC - Time.get_ticks_msec()))
	if frame == 3:
		if not main.roster.any(func(fighter: Resource) -> bool: return fighter.fighter_id == wanted):
			_fail("No fighter has the id %s." % wanted)
			return true
		main._show_screen(main.Screen.SELECT)
	if match_frame > 0:
		return _record_match()
	if frame > 10 and frame % 8 == 0:
		if main.screen == main.Screen.SELECT:
			var picked: bool = main._selected_profile(1).fighter_id == wanted
			if main._selected_profile(0).fighter_id == wanted:
				_press("ed_p1_select_next")  # the CPU cannot take player 1's fighter
			else:
				_press("ed_confirm" if picked else "ed_p2_select_next")
		elif main.screen == main.Screen.MATCH:
			return _start_match()
	if frame > MENU_LIMIT:
		_fail("The match did not start from the select screen.")
		return true
	return false

func _start_match() -> bool:
	var home: Resource = main.backdrop.definition
	if main.fighters[1].definition.fighter_id != wanted or home.stage_id != main.fighters[1].definition.home_stage_id:
		_fail("The match opened on %s, not on the home stage of %s." % [home.stage_id, wanted])
		return true
	match_frame = frame
	last_frame = frame + ceili((_loop_seconds(home) + 2.0) * 1000.0 / FRAME_MSEC)
	print("%s on %s, %d s" % [wanted, home.stage_id, (last_frame - frame) * FRAME_MSEC / 1000])
	return false

func _record_match() -> bool:
	for fighter in main.fighters:
		fighter.health = maxi(fighter.health, 60)  # no knockout before the loop ends
	# Halfway, player 1 walks right, so the fighters uncover the left side.
	var halfway := (match_frame + last_frame) / 2
	if frame == halfway:
		Input.action_press("ed_p1_right")
	elif frame == halfway + 50:
		Input.action_release("ed_p1_right")
	return frame >= last_frame

func _loop_seconds(stage: Resource) -> float:
	var longest := 0.0
	for layer in stage.background_layers:
		if layer.texture is AnimatedTexture:
			var total := 0.0
			for index in layer.texture.frames:
				total += layer.texture.get_frame_duration(index)
			longest = maxf(longest, total)
		if layer.texture != null and layer.scroll_speed.x != 0.0:
			longest = maxf(longest, layer.texture.get_width() / absf(layer.scroll_speed.x))
	return longest

func _finalize() -> void:
	if FileAccess.file_exists(RECORDING_SAVE):
		DirAccess.remove_absolute(RECORDING_SAVE)

func _press(action: String) -> void:
	for pressed in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		if pressed:
			Input.parse_input_event(event)
		else:
			create_timer(0.1).timeout.connect(Input.parse_input_event.bind(event))

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
