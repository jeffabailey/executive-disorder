extends SceneTree
# Records one stage of the running game. Player 1 walks right, so parallax shows.
# godot --path . --script <this file> --write-movie OUT/stage.avi --fixed-fps 20 --quit-after 330 -- <stage_id>
var elapsed := 0.0
var main: Node

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_show_stage.call_deferred()

func _show_stage() -> void:
	var wanted := StringName(OS.get_cmdline_user_args()[0])
	for index in main.stages.size():
		if main.stages[index].stage_id == wanted:
			if main.has_method("begin_match"):
				main.begin_match()  # skips the title sequence
			main._load_stage(index)
			return
	push_error("No stage has the id %s." % wanted)
	quit(1)

func _process(delta: float) -> bool:
	elapsed += delta
	if elapsed > 8.0 and elapsed < 12.5:
		Input.action_press("ed_p1_right")
	else:
		Input.action_release("ed_p1_right")
	return false
