extends SceneTree
# Records one fighter going through every pose, against a second fighter who stands still.
# godot --path . --script <this file> --write-movie OUT/fighter.avi --fixed-fps 20 -- <fighter_id> <opponent_id>
const HOLDS := [  # action, from, to
	["right", 1.8, 2.6], ["jump", 2.9, 3.0], ["duck", 4.2, 4.7], ["left", 5.0, 5.8], ["duck", 5.2, 5.8],
	["attack", 6.1, 6.2], ["attack", 6.8, 6.9], ["special", 7.5, 7.6],
]
var elapsed := 0.0
var next_event := 0
var main: Node

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_begin.call_deferred()

func _begin() -> void:
	var wanted := OS.get_cmdline_user_args()
	for slot in 2:
		var index := -1
		for candidate in main.roster.size():
			if wanted.size() == 2 and main.roster[candidate].fighter_id == StringName(wanted[slot]):
				index = candidate
		if index < 0:
			push_error("Give two fighter ids from content/fighters.")
			quit(1)
			return
		main.selected_roster_indices[slot] = index
	main.cpu_enabled = false
	main._load_home_stage()
	main.begin_match()
	elapsed = 0.0

func _process(delta: float) -> bool:
	elapsed += delta
	for action in ["left", "right", "jump", "duck", "attack", "special"]:
		var held := false
		for hold in HOLDS:
			held = held or (hold[0] == action and elapsed >= hold[1] and elapsed < hold[2])
		if held:
			Input.action_press("ed_p1_" + action)
		else:
			Input.action_release("ed_p1_" + action)
	var events: Array = [
		[8.6, func() -> void: main.fighters[0].take_damage(7, -20.0)],
		[9.4, func() -> void: main.fighters[0].take_damage(20, -40.0)],
		[10.2, func() -> void: main.fighters[0].health = 20],
		[12.0, func() -> void: main.fighters[1].take_damage(1000, 60.0)],
		[14.6, func() -> void: main._start_next_round()],
		[16.2, func() -> void: main.fighters[0].take_damage(1000, -60.0)],
		[18.0, func() -> void: main._start_next_round()],
		[19.6, func() -> void: main.fighters[0].health = 50; main.round_seconds = 0.0],
		[21.2, func() -> void: quit()],
	]
	if next_event < events.size() and elapsed >= events[next_event][0]:
		next_event += 1
		events[next_event - 1][1].call()
	return false
