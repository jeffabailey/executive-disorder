extends SceneTree
# Records one stage of the running game for one full loop. Player 1 walks right, so parallax shows.
# godot --path . --script <this file> --write-movie OUT/stage.avi --fixed-fps 20 -- <stage_id>
# Stage animations follow the real clock, so this holds each frame back to real time.
const FRAME_MSEC := 50  # one frame at --fixed-fps 20

var main: Node
var frame := 0
var last_frame := 0
var started_msec := 0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Give one stage id from content/stages.")
		return
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_show_stage.call_deferred(StringName(args[0]))

func _show_stage(wanted: StringName) -> void:
	for index in main.stages.size():
		if main.stages[index].stage_id == wanted:
			main.begin_match()  # skips the title sequence
			main._load_stage(index)
			started_msec = Time.get_ticks_msec()
			last_frame = ceili((_loop_seconds(main.stages[index]) + 2.0) * 1000.0 / FRAME_MSEC)
			return
	_fail("No stage has the id %s." % wanted)

func _process(_delta: float) -> bool:
	if last_frame == 0:
		return false
	frame += 1
	OS.delay_msec(maxi(0, started_msec + frame * FRAME_MSEC - Time.get_ticks_msec()))
	for fighter in main.fighters:
		fighter.health = maxi(fighter.health, 60)  # no knockout before the loop ends
	if frame == last_frame / 2:
		Input.action_press("ed_p1_right")
	elif frame == last_frame / 2 + 90:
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

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
