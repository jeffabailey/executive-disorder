extends SceneTree

const Catalog = preload("res://src/data/content_catalog.gd")
const FighterActor = preload("res://src/actors/fighter.gd")
const MatchController = preload("res://src/game/match_controller.gd")
const StageBackdrop = preload("res://src/world/stage_backdrop.gd")
const StageLayer = preload("res://src/data/stage_layer_definition.gd")
const LARGE_ROSTER := 300
const LARGE_ROSTER_FOLDER := "user://smoke_large_roster"
const TEST_SAVE := "user://smoke_gauntlet.json"
var failed := false
var script_errors := ScriptErrors.new()

## A script error stops a check half way, so it must fail the run as well.
class ScriptErrors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1

func _initialize() -> void:
	OS.add_logger(script_errors)
	call_deferred("_run_checks")

func _run_checks() -> void:
	var real_save := GauntletSave.new().path
	var real_run := FileAccess.get_file_as_string(real_save) if FileAccess.file_exists(real_save) else ""
	# First, while no other check holds art in the resource cache.
	_check_art_on_demand()
	_check_art_loader()
	await _check_nested_wait()
	_check_large_roster()
	_check_run_rules()
	await _check_solo_run()
	_check_solo_losses()
	_check_large_congratulations()
	_check_save_file()
	_check_resume()
	_check_large_select()
	_check_held_select()
	var fighters := Catalog.fighters()
	var stages := _load_all_stages()
	_check_catalog_id_validation()
	_check(fighters.size() >= 2, "The catalog must contain the starter fighters.")
	_check(stages.size() >= 2, "The catalog must contain the starter stages.")
	await _check_custom_stage_layer()
	_check_art_stage(stages, &"capital_plaza")
	_check_art_stage(stages, &"mar_a_lago")
	_check_art_stage(stages, &"lincoln_memorial")
	_check_art_stage(stages, &"delaware_crossing")
	_check_art_stage(stages, &"yosemite_valley")
	_check_art_stage(stages, &"wilmington_station")
	_check_parallax_coverage(stages)
	await _check_opening_flow()
	await _check_gamepad_flow()
	var by_id: Dictionary = {}
	for fighter in fighters:
		by_id[fighter.fighter_id] = fighter
		_check(fighter.special_move != null, "%s needs a special move." % fighter.display_name)
		_check(Catalog.stage_ids().has(fighter.home_stage_id), "%s needs a home stage." % fighter.display_name)
	_check(by_id.has(&"obama"), "Obama must be present in the catalog.")
	_check(by_id.has(&"trump"), "Trump must be present in the catalog.")
	_check(by_id.has(&"lincoln"), "Lincoln must be present in the catalog.")
	if by_id.has(&"lincoln"):
		_check_fighter_art(by_id[&"lincoln"])
	_check(by_id.has(&"washington"), "Washington must be present in the catalog.")
	if by_id.has(&"washington"):
		_check_fighter_art(by_id[&"washington"])
		_check(by_id[&"washington"].home_stage_id == &"delaware_crossing", "Washington's home stage must be the Delaware Crossing.")
	_check(by_id.has(&"teddy"), "Roosevelt must be present in the catalog.")
	if by_id.has(&"teddy"):
		_check_fighter_art(by_id[&"teddy"])
		_check(by_id[&"teddy"].home_stage_id == &"yosemite_valley", "Roosevelt's home stage must be Yosemite Valley.")
	_check(by_id.has(&"biden"), "Biden must be present in the catalog.")
	if by_id.has(&"biden"):
		_check_fighter_art(by_id[&"biden"])
		_check(by_id[&"biden"].home_stage_id == &"wilmington_station", "Biden's home stage must be Wilmington Station.")
	if by_id.has(&"obama") and by_id.has(&"trump"):
		_check(by_id[&"obama"].special_move.move_id == &"obamacare_sweep", "Obama's move resource must stay independently named.")
		_check(by_id[&"trump"].special_move.move_id == &"maga_attack", "Trump's move resource must stay independently named.")
		_check(by_id[&"obama"].special_move.attack_kind == "sweep", "Obama's signature move must use sweep behavior.")
		_check(by_id[&"trump"].special_move.attack_kind == "projectile", "Trump's signature move must use projectile behavior.")
		_check(by_id[&"obama"].home_stage_id != by_id[&"trump"].home_stage_id, "The starter fighters need distinct home stages.")
		_check(by_id[&"trump"].home_stage_id == &"mar_a_lago", "Trump's home stage must be Mar-a-Lago.")
		_check(by_id[&"obama"].home_stage_id == &"capital_plaza", "Obama's home stage must be the Capital Plaza.")
		_check(by_id[&"lincoln"].home_stage_id == &"lincoln_memorial", "Lincoln's home stage must be the Lincoln Memorial.")
		_check(by_id[&"obama"].hair_style == "close_crop" and by_id[&"trump"].hair_style == "swept", "The starter fighters must use distinct reusable art profiles.")
		_check(by_id[&"obama"].tie_color != by_id[&"trump"].tie_color, "The starter fighters must have distinct costume palettes.")
		_check_fighter_art(by_id[&"obama"])
		_check_fighter_art(by_id[&"trump"])
		_check_special_behaviors(by_id[&"obama"], by_id[&"trump"])
	DirAccess.remove_absolute(TEST_SAVE)
	_check((FileAccess.get_file_as_string(real_save) if FileAccess.file_exists(real_save) else "") == real_run, "The checks must not change the run of the player.")
	# The audio thread releases the stopped menu cues.
	await create_timer(0.3).timeout
	OS.remove_logger(script_errors)
	quit(1 if failed or script_errors.count > 0 else 0)

## The roster must be able to grow to hundreds: only the art on screen is loaded.
func _check_art_on_demand() -> void:
	var roster := Catalog.fighters()
	_check(_cached_art(roster).is_empty(), "Listing the roster must not load art: %s" % [_cached_art(roster)])
	var game := _new_game()
	get_root().add_child(game)
	game.set_process(false)
	_check_only_screen_art(game, "The title")
	game.title.skip_to_title()
	game.title.confirm()
	for tap in range(roster.size() + 1):
		_tap(game, "ed_p2_select_next")
		game._finish_art()
	_check_only_screen_art(game, "Character select")
	_tap(game, "ed_p1_select_next")
	_tap(game, "ed_confirm")
	game.art.finish()
	game._process(MatchController.VERSUS_SECONDS)
	_check(game.screen == MatchController.Screen.MATCH, "The match must start when its art is loaded.")
	_check_only_screen_art(game, "The match")
	_tap(game, "ed_open_select")
	_tap(game, "ed_p2_select_next")
	_tap(game, "ed_confirm")
	game._finish_art()
	game.art._loaded.erase(Catalog.stage_path(game.stage_id))
	game._process(MatchController.VERSUS_SECONDS)
	_check(game.screen == MatchController.Screen.VERSUS, "The versus screen must wait for the art of the match.")
	game.art.finish()
	game._process(0.01)
	_check(game.screen == MatchController.Screen.MATCH, "The match must start as soon as its art is here.")
	game.free()
	_check(_cached_art(roster).is_empty(), "Closing the game must release its art: %s" % [_cached_art(roster)])

func _check_only_screen_art(game: MatchController, screen_name: String) -> void:
	var expected: Array[String] = [Catalog.stage_path(game.stage_id)]
	for player in range(2):
		expected.append(game._selected_profile(player).sprite_sheet_path)
	var cached := _cached_art(game.roster)
	cached.sort()
	expected.sort()
	_check(cached == expected, "%s must hold two sheets and one stage, not %s." % [screen_name, cached])

## The sheets and stages in memory, which are the large art.
func _cached_art(roster: Array[FighterDefinition]) -> Array[String]:
	var cached: Array[String] = []
	for fighter in roster:
		if ResourceLoader.has_cached(fighter.sprite_sheet_path):
			cached.append(fighter.sprite_sheet_path)
	for stage_id in Catalog.stage_ids():
		if ResourceLoader.has_cached(Catalog.stage_path(stage_id)):
			cached.append(Catalog.stage_path(stage_id))
	return cached

func _check_art_loader() -> void:
	var loader := ArtLoader.new()
	var paths: Array[String] = []
	for fighter in Catalog.fighters():
		paths.append(fighter.portrait_path)
	loader.keep(paths)
	_check(loader._loading.size() == ArtLoader.MAX_LOADS, "The loader must limit how much it loads at once.")
	_check(loader.is_loading(paths[0]) and loader.texture(paths[0]) == null, "Art on its way must not look ready.")
	var last: Array[String] = [paths[-1]]
	loader.keep(last)
	loader.finish()
	_check(loader.texture(paths[-1]) != null, "The loader must supply the wanted art.")
	loader.release()
	for path in paths:
		_check(not ResourceLoader.has_cached(path), "The loader must release art that is not wanted: %s" % path)

## Godot runs deferred calls while it blocks on a load. A loader that blocks can
## then be called again inside its own wait, and lose the art.
func _check_nested_wait() -> void:
	# This function must not itself run in a deferred call, or nothing nests.
	await process_frame
	var loader := ArtLoader.new()
	var sheets: Array[String] = []
	for fighter in Catalog.fighters():
		sheets.append(fighter.sprite_sheet_path)
	loader.keep(sheets)
	loader.finish.call_deferred()
	loader.finish()
	for path in sheets:
		_check(loader.texture(path) != null, "A nested wait must not lose art: %s" % path)
	loader.release()

func _check_large_roster() -> void:
	DirAccess.make_dir_recursive_absolute(LARGE_ROSTER_FOLDER)
	var source := Catalog.fighters()[0]
	for index in range(LARGE_ROSTER):
		var fighter := source.duplicate() as FighterDefinition
		fighter.fighter_id = StringName("fighter_%03d" % index)
		ResourceSaver.save(fighter, LARGE_ROSTER_FOLDER.path_join("%s.tres" % fighter.fighter_id))
	var roster := Catalog.fighters(LARGE_ROSTER_FOLDER)
	_check(roster.size() == LARGE_ROSTER, "The catalog must list %d fighters, not %d." % [LARGE_ROSTER, roster.size()])
	_check(_cached_art(roster).is_empty(), "A large roster must not load art.")
	for file in DirAccess.get_files_at(LARGE_ROSTER_FOLDER):
		DirAccess.remove_absolute(LARGE_ROSTER_FOLDER.path_join(file))
	DirAccess.remove_absolute(LARGE_ROSTER_FOLDER)

func _load_all_stages() -> Array[StageDefinition]:
	var stages: Array[StageDefinition] = []
	for stage_id in Catalog.stage_ids():
		var stage := load(Catalog.stage_path(stage_id)) as StageDefinition
		_check(stage != null and stage.stage_id == stage_id, "The file %s.tres must hold the stage with that ID." % stage_id)
		if stage != null:
			stages.append(stage)
	return stages

func _check_catalog_id_validation() -> void:
	var misfiled := FighterDefinition.new()
	misfiled.fighter_id = &"first"
	misfiled.special_move = SpecialMoveDefinition.new()
	misfiled.home_stage_id = &"capital_plaza"
	_check(Catalog._fighter_error(misfiled, &"first").is_empty(), "A complete fighter must be accepted.")
	_check(not Catalog._fighter_error(misfiled, &"second").is_empty(), "A file name that is not the fighter ID must be rejected.")
	misfiled.home_stage_id = &"no_such_stage"
	_check(not Catalog._fighter_error(misfiled, &"first").is_empty(), "A fighter without a home stage must be rejected.")
	var seen_ids: Dictionary = {}
	_check(Catalog._content_id_error(&"first", seen_ids, "fighter").is_empty(), "The first content ID must be accepted.")
	seen_ids[&"first"] = true
	_check(not Catalog._content_id_error(&"first", seen_ids, "fighter").is_empty(), "Duplicate content IDs must be rejected.")
	_check(not Catalog._content_id_error(&"", seen_ids, "fighter").is_empty(), "Blank content IDs must be rejected.")

func _check_custom_stage_layer() -> void:
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.6, 0.9))
	var layer := StageLayer.new() as StageLayerDefinition
	layer.texture = ImageTexture.create_from_image(image)
	layer.position = Vector2(0, 200)
	layer.scale = Vector2(4, 4)
	layer.scroll_speed = Vector2(12, 0)
	var stage := StageDefinition.new()
	stage.background_layers.append(layer)
	_check(stage.background_layers.size() == 1 and stage.background_layers[0].texture != null, "Stages must accept imported parallax texture layers.")
	var backdrop := StageBackdrop.new() as StageBackdrop
	backdrop.definition = stage
	get_root().add_child(backdrop)
	await process_frame
	await process_frame
	backdrop.free()

func _check_art_stage(stages: Array[StageDefinition], stage_id: StringName) -> void:
	var matches := stages.filter(func(stage: StageDefinition) -> bool: return stage.stage_id == stage_id)
	_check(matches.size() == 1, "The %s stage must be present in the catalog." % stage_id)
	if matches.is_empty():
		return
	var art_stage := matches[0] as StageDefinition
	_check(not art_stage.draw_procedural_foreground, "The %s art brings its own crowd and floor." % stage_id)
	var animated_layers := 0
	for layer in art_stage.background_layers:
		_check(layer.texture != null, "Every %s layer needs a texture." % stage_id)
		var animation := layer.texture as AnimatedTexture
		if animation == null:
			continue
		animated_layers += 1
		_check(not animation.one_shot and not animation.pause, "Stage animations must loop.")
		for frame in range(animation.frames):
			var texture := animation.get_frame_texture(frame)
			_check(texture != null and texture.get_size() == animation.get_size(), "Animation frame %d must exist and match the first frame's size." % frame)
			_check(animation.get_frame_duration(frame) > 0.0, "Animation frame %d needs a positive duration." % frame)
	_check(animated_layers == 3, "The %s stage needs crowd, joke, and runner animations." % stage_id)

func _check_opening_flow() -> void:
	var game := _new_game()
	get_root().add_child(game)
	game.set_process(false)
	var title := game.title
	_check(game.screen == MatchController.Screen.TITLE and title.visible, "The game must open on the title sequence.")
	_check(not game.fighters[0].visible, "The match fighters must stay hidden during the opening.")
	_check(title.phase == TitleSequence.Phase.FACE_OFF, "The opening must start with the street face-off.")
	var street := title.camera_top()
	var seen: Array[int] = []
	for tick in range(500):
		title.step(0.05)
		if not seen.has(title.phase):
			seen.append(title.phase)
		if seen.has(TitleSequence.Phase.TITLE) and title.phase == TitleSequence.Phase.FACE_OFF:
			break
	_check(seen == [0, 1, 2, 3] and title.phase == TitleSequence.Phase.FACE_OFF, "The opening must run in order and then repeat.")
	_check(is_equal_approx(game.round_seconds, 99.0), "The match clock must not run behind the title.")
	title.confirm()
	_check(title.phase == TitleSequence.Phase.TITLE and game.screen == MatchController.Screen.TITLE, "The first press must skip to the title.")
	_check(title.camera_top() == 0.0 and street > 0.0, "The camera must climb from the street to the sky.")
	title.step(1.0)
	for duelist in title._duelists:
		_check(duelist.visible and Rect2(Vector2.ZERO, TitleSequence.VIEW).has_point(duelist.position - Vector2(0, 200)), "Both fighters must stand on the title screen.")
	title.confirm()
	_check(game.screen == MatchController.Screen.SELECT and not title.visible, "A press on the title must open character select.")
	_tap(game, "ed_cancel")
	_check(game.screen == MatchController.Screen.TITLE, "Cancel must return to the title when select opened from it.")
	title.confirm()
	Input.action_press("ed_confirm")
	game._process(0.01)
	_check(game.screen == MatchController.Screen.VERSUS, "Confirming the fighters must show the versus screen.")
	game._process(0.01)
	_check(game.screen == MatchController.Screen.VERSUS, "A held confirm button must not skip the versus screen.")
	Input.action_release("ed_confirm")
	game.art.finish()
	game._process(MatchController.VERSUS_SECONDS)
	_check(game.screen == MatchController.Screen.MATCH and game.fighters[0].visible, "The match must follow the versus screen.")
	_tap(game, "ed_change_stage")
	game._finish_art()
	var match_stage := game.backdrop.definition
	_tap(game, "ed_open_select")
	_check(_shows_right_home_stage(game), "Character select must preview the opponent's home stage.")
	_tap(game, "ed_p2_select_next")
	_check(_shows_right_home_stage(game), "The stage preview must follow the opponent.")
	_check(game._select_hint(0).begins_with("← / →" if game._has_gamepad(0) else "Q / E"), "Player one's hint must name the connected device's buttons.")
	if not game._has_gamepad(1):
		_check(game._select_hint(1).begins_with("↑ / ↓" if game._has_gamepad(0) else "U / O"), "The CPU hint must name the buttons that change the CPU opponent.")
	_tap(game, "ed_cancel")
	_check(game.backdrop.definition == match_stage, "Cancel must bring back the stage of the match.")
	_check(game.screen == MatchController.Screen.MATCH, "Cancel must return to a match in progress.")
	await process_frame
	game.free()

## Random runs of 2 to 300 fighters; a failure names its seed.
func _check_run_rules() -> void:
	_check((GauntletRun.new() as Object) is not Node, "The run rules must not depend on the scene.")
	var orders: Dictionary = {}
	for sequence in range(60):
		var random := RandomNumberGenerator.new()
		random.seed = sequence
		var roster: Array[StringName] = []
		for index in range(2 if sequence == 0 else 300 if sequence == 1 else random.randi_range(2, 300)):
			roster.append(StringName("f%d" % index))
		var run := GauntletRun.start(roster[0], roster[-1], roster, random)
		var label := "Seed %d, %d fighters: " % [sequence, roster.size()]
		var allowed := 3 + (roster.size() - 1) / 10
		_check(run.remaining[0] == roster[-1], label + "the picked opponent must be first.")
		_check(run.continues == allowed, label + "the run must start with %d continues." % allowed)
		var losses := 0
		var over := false
		while not run.is_complete() and not over:
			var opponent := run.remaining[0]
			if random.randf() < 0.1:
				losses += 1
				over = not run.record_loss()
				_check(run.remaining[0] == opponent, label + "a loss must keep the opponent.")
				_check(over == (losses > allowed), label + "the run must end on the first loss without a continue.")
			else:
				run.record_win()
				_check(run.beaten[-1] == opponent, label + "a win must beat the current opponent.")
			_check(run.continues + mini(losses, allowed) == allowed, label + "each loss must cost one continue.")
			var everyone: Array[StringName] = [run.player]
			everyone.append_array(run.beaten)
			everyone.append_array(run.remaining)
			everyone.sort()
			var expected := roster.duplicate()
			expected.sort()
			if everyone != expected:
				_check(false, label + "each fighter must be the player, beaten, or remaining, once.")
				break
	for order_seed in range(20):
		var random := RandomNumberGenerator.new()
		random.seed = order_seed
		var ids: Array[StringName] = [&"a", &"b", &"c", &"d", &"e"]
		orders[str(GauntletRun.start(&"a", &"b", ids, random).remaining)] = true
	_check(orders.size() > 1, "The order after the first opponent must change between runs.")

## A game that keeps its run in a test file and starts without one.
func _new_game(keep_save: bool = false) -> MatchController:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate() as MatchController
	game.save.path = TEST_SAVE
	if not keep_save:
		game.save.clear()
	return game

func _open_solo_select() -> MatchController:
	var game := _new_game()
	get_root().add_child(game)
	game.set_process(false)
	game.run_random.seed = 7
	game.title.skip_to_title()
	game.title.confirm()
	return game

func _win_match(game: MatchController, winner: int) -> void:
	while not game.match_over:
		if game.round_finished:
			_tap(game, "ed_advance")
		game.fighters[1 - winner].take_damage(1000, 0.0)

func _reach_match(game: MatchController) -> void:
	game.art.finish()
	game._process(MatchController.VERSUS_SECONDS)

func _check_solo_run() -> void:
	var game := _open_solo_select()
	for tap in range(game.roster.size()):
		_tap(game, "ed_p1_select_next")
		_check(game.selected_roster_indices[0] != game.selected_roster_indices[1], "The CPU must not take the fighter of a solo player.")
	for direction in ["ed_p2_select_next", "ed_p2_select_prev"]:
		var offered: Dictionary = {}
		for tap in range(game.roster.size() - 1):
			_tap(game, direction)
			offered[game.selected_roster_indices[1]] = true
		_check(offered.size() == game.roster.size() - 1 and not offered.has(game.selected_roster_indices[0]), "A solo player must be able to pick each other fighter.")
	var picked := game._selected_profile(1).fighter_id
	_tap(game, "ed_confirm")
	var fought: Array[StringName] = []
	for fight in range(game.roster.size() - 1):
		_check(game.screen == MatchController.Screen.VERSUS, "Each fight must open on the versus screen.")
		_reach_match(game)
		var opponent := game.fighters[1].definition
		fought.append(opponent.fighter_id)
		_check(game.backdrop.definition.stage_id == opponent.home_stage_id, "%s must fight on their home stage." % opponent.display_name)
		_check(game.fighters[0].definition == game._selected_profile(0) and game.cpu_enabled, "The player must keep their fighter in the run.")
		game.art.finish()
		if game.run.remaining.size() > 1:
			var next := game._find_fighter(game.run.remaining[1])
			_check(game.art.texture(next.sprite_sheet_path) != null and game.art.stage(Catalog.stage_path(next.home_stage_id)) != null, "The art of the next fight must load during this one.")
		_check(_cached_art(game.roster).size() <= 5, "A match must hold only the art of this fight and the next.")
		_win_match(game, 0)
		game._process(0.01)
		_check(game.hud.detail.begins_with("%d OF %d BEATEN" % [fight + 1, game.roster.size() - 1]), "The result must show the progress of the run.")
		if fight < game.roster.size() - 2:
			_tap(game, "ed_advance")
	_check(fought[0] == picked, "The picked opponent must be first.")
	var unique: Dictionary = {}
	for fighter_id in fought:
		unique[fighter_id] = true
	_check(unique.size() == game.roster.size() - 1 and not unique.has(game._selected_profile(0).fighter_id), "A run must meet every other fighter once: %s" % [fought])
	_check(game.run.is_complete() and game.winner_text == "ALL OPPONENTS BEATEN!", "The last win must complete the run.")
	_tap(game, "ed_advance")
	_check(game.screen == MatchController.Screen.CONGRATULATIONS and game.congratulations.visible, "A complete run must lead to the congratulations.")
	var shown: Array[StringName] = []
	for profile in game.congratulations._beaten:
		shown.append(profile.fighter_id)
	_check(shown == fought, "The congratulations must show each beaten fighter: %s" % [shown])
	game._finish_art()
	for profile in game.congratulations._beaten:
		_check(game.art.texture(profile.portrait_path) != null, "%s's portrait must load for the congratulations." % profile.display_name)
	_check(_cached_art(game.roster).size() == 2, "The congratulations must hold only the winner's sheet and stage.")
	_check(game.backdrop.definition.stage_id == game._selected_profile(0).home_stage_id, "The winner must celebrate at home.")
	_check(not game.congratulations.scrolls(), "A small roster must fit without scrolling.")
	_tap(game, "ed_confirm")
	_check(game.screen == MatchController.Screen.SELECT and game.run == null and not game.congratulations.visible, "The congratulations must lead to character select.")
	await process_frame
	game.free()

func _check_large_select() -> void:
	for count in [2, 6, 7, LARGE_ROSTER]:
		var roster: Array[FighterDefinition] = []
		for index in range(count):
			var fighter := FighterDefinition.new()
			fighter.portrait_path = "portrait_%d" % index
			roster.append(fighter)
		var screen := SelectScreen.new()
		get_root().add_child(screen)
		screen.setup(roster, ArtLoader.new())
		screen.open([0, 1])
		var area := Rect2(380, 590, 520, 90)
		for pick in range(count) + range(count - 1, -1, -1):
			screen.change_pick(0, pick)
			var tile := screen._tile_rect(pick)
			var paths := screen.portrait_paths()
			if not area.encloses(tile) or tile.size.x != SelectScreen.TILE_SIZE or not paths.has(roster[pick].portrait_path):
				_check(false, "Fighter %d of %d must be in the strip at full size." % [pick + 1, count])
				break
			_check(paths.size() <= SelectScreen.VISIBLE_TILES + 2, "Character select may load only the portraits near the strip, not %d." % paths.size())
			_check(area.encloses(screen._tile_rect(screen._first_tile)) and area.encloses(screen._tile_rect(screen._last_tile())), "The strip must stay between the hints.")
		screen.free()

func _check_held_select() -> void:
	var game := _open_solo_select()
	# The six real fighters, repeated, so that the loader finds the art.
	var real := game.roster
	var many: Array[FighterDefinition] = []
	for index in range(LARGE_ROSTER):
		many.append(real[index % real.size()])
	game.roster = many
	game.select_screen._roster = many
	game.selected_roster_indices = [0, 150]
	game.select_screen.open(game.selected_roster_indices)
	Input.action_press("ed_p1_select_next")
	game._process(0.01)
	_check(game.selected_roster_indices[0] == 1, "A press must move one fighter.")
	for frame in range(20):
		game._process(1.0 / 60.0)
	_check(game.selected_roster_indices[0] == 1, "A short press must not repeat.")
	var visited: Dictionary = {}
	var seconds := 0.0
	while visited.size() < LARGE_ROSTER - 1 and seconds < 30.0:
		seconds += 1.0 / 60.0
		game._process(1.0 / 60.0)
		visited[game.selected_roster_indices[0]] = true
	_check(visited.size() >= LARGE_ROSTER - 1 and seconds < 15.0, "A held button must reach every fighter in 15 seconds, not %d in %.1f." % [visited.size(), seconds])
	Input.action_release("ed_p1_select_next")
	game._process(0.01)
	var stopped: int = game.selected_roster_indices[0]
	for frame in range(60):
		game._process(1.0 / 60.0)
	_check(game.selected_roster_indices[0] == stopped, "A released button must stop.")
	# A button held from another screen must not start to repeat.
	Input.action_press("ed_p1_select_next")
	game._show_screen(MatchController.Screen.SELECT)
	for frame in range(60):
		game._process(1.0 / 60.0)
	_check(game.selected_roster_indices[0] == stopped, "A button held from another screen must not move the cursor.")
	Input.action_release("ed_p1_select_next")
	game.free()

func _check_save_file() -> void:
	var save := GauntletSave.new()
	save.path = "res://tests/fixtures/gauntlet_v1.json"
	var old := save.load_run()
	_check(old != null and old.player == &"lincoln" and old.beaten == ([&"trump", &"biden"] as Array[StringName]) and old.remaining == ([&"washington", &"obama", &"teddy"] as Array[StringName]) and old.continues == 2, "A version 1 save must stay readable.")
	save.path = TEST_SAVE
	for text in ["", "{", "[]", "{}", '{"version": 2, "player": "a", "beaten": [], "remaining": ["b"], "continues": 1}',
			'{"version": 1, "player": "a", "beaten": ["b"], "remaining": ["b"], "continues": 1}',
			'{"version": 1, "player": "a", "beaten": [], "remaining": ["a"], "continues": 1}',
			'{"version": 1, "player": "a", "beaten": [], "remaining": [3], "continues": 1}',
			'{"version": 1, "player": "a", "beaten": [], "remaining": ["b"], "continues": -1}',
			'{"version": 1, "player": "a", "beaten": [], "continues": 1}']:
		var file := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		_check(save.load_run() == null, "A damaged save must be ignored: %s" % text)
	save.path = "user://no_such_folder/gauntlet.json"
	_check(not save.store(old), "A save that cannot be written must say so.")
	# Save, reload, and change the roster at random: the run must stay whole.
	save.path = TEST_SAVE
	for sequence in range(40):
		var random := RandomNumberGenerator.new()
		random.seed = sequence
		var everyone: Array[StringName] = []
		for index in range(random.randi_range(4, 60)):
			everyone.append(StringName("f%d" % index))
		var run := GauntletRun.start(everyone[0], everyone[1], everyone, random)
		for change in range(6):
			for win in range(mini(random.randi_range(0, 5), run.remaining.size())):
				run.record_win()
			_check(save.store(run), "The run must be saved.")
			var loaded := save.load_run()
			_check(loaded.to_data() == run.to_data(), "Seed %d: a run must not change on disk." % sequence)
			var roster := everyone.filter(func(id: StringName) -> bool: return id == run.player or random.randf() < 0.8)
			if roster.size() < 2:
				continue
			var kept := loaded.remaining.filter(func(id: StringName) -> bool: return roster.has(id))
			_check(loaded.reconcile(roster, random), "The run must go on while its fighter is in the roster.")
			_check(loaded.remaining.slice(0, kept.size()) == kept, "Seed %d: a new roster must keep the order, with new fighters last." % sequence)
			var members: Array[StringName] = [loaded.player]
			members.append_array(loaded.beaten)
			members.append_array(loaded.remaining)
			members.sort()
			roster.sort()
			_check(members == roster, "Seed %d: a run must match the new roster." % sequence)
			run = loaded
		_check(not run.reconcile([&"someone_else"], random), "A run without its fighter must end.")
	save.clear()
	_check(not save.exists(), "Clear must delete the save.")

## Closes the game without a warning, as a crash does, and opens it again.
func _reopen(game: MatchController) -> MatchController:
	game.free()
	var next := _new_game(true)
	get_root().add_child(next)
	next.set_process(false)
	next.title.skip_to_title()
	next.title.confirm()
	return next

func _check_resume() -> void:
	var game := _open_solo_select()
	_check(game.screen == MatchController.Screen.SELECT, "Without a save, the title must lead to character select.")
	_tap(game, "ed_confirm")
	_reach_match(game)
	_win_match(game, 0)
	var expected := game.run.to_data()
	game = _reopen(game)
	_check(game.screen == MatchController.Screen.RESUME and game.resume.visible, "A saved run must be offered after the title.")
	_tap(game, "ed_cancel")
	_check(game.screen == MatchController.Screen.TITLE, "Cancel must go back to the title.")
	game.title.confirm()
	_tap(game, "ed_confirm")
	_check(game.screen == MatchController.Screen.VERSUS and game.run.to_data() == expected, "Continue must bring back the run after a win.")
	_reach_match(game)
	_check(game.fighters[0].definition.fighter_id == game.run.player and game.fighters[1].definition.fighter_id == game.run.remaining[0], "Continue must bring back both fighters.")
	_check(_shows_right_home_stage(game), "Continue must go to the opponent's home stage.")
	_win_match(game, 1)
	_check(game.run.continues == 2, "The loss must use a continue.")
	game = _reopen(game)
	_tap(game, "ed_confirm")
	_check(game.run.continues == 2 and game.run.remaining[0] == expected.remaining[0], "To close the game after a loss must not give the continue back.")
	game = _reopen(game)
	_tap(game, "ed_scroll_down")
	_tap(game, "ed_confirm")
	_check(game.screen == MatchController.Screen.SELECT and game.save.load_run().continues == 2, "The choice of a new run must keep the old one until the fighters are confirmed.")
	_tap(game, "ed_toggle_mode")
	_tap(game, "ed_start_match")
	_reach_match(game)
	_win_match(game, 0)
	_check(game.save.load_run().continues == 2, "Local versus must not touch the saved run.")
	game = _reopen(game)
	game.offered_run.continues = 0
	_tap(game, "ed_confirm")
	_reach_match(game)
	_win_match(game, 1)
	_check(game.run_over and not game.save.exists(), "Game over must delete the save.")
	game = _reopen(game)
	_check(game.screen == MatchController.Screen.SELECT, "Nothing may be offered after game over.")
	_tap(game, "ed_confirm")
	while not game.run.is_complete():
		_reach_match(game)
		_win_match(game, 0)
		if not game.run.is_complete():
			_tap(game, "ed_advance")
	var beaten := game.run.beaten.duplicate()
	game = _reopen(game)
	_check(game.screen == MatchController.Screen.CONGRATULATIONS and game.run.beaten == beaten, "A complete run must open on its congratulations.")
	_tap(game, "ed_confirm")
	_check(game.screen == MatchController.Screen.SELECT and not game.save.exists(), "The end of the congratulations must delete the save.")
	var gone := GauntletRun.start(&"nobody", &"obama", [&"nobody", &"obama"], RandomNumberGenerator.new())
	game.save.store(gone)
	game = _reopen(game)
	_check(game.screen == MatchController.Screen.SELECT and not game.save.exists(), "A run whose fighter left the roster must be discarded.")
	game.save.path = "user://no_such_folder/gauntlet.json"
	_tap(game, "ed_confirm")
	_reach_match(game)
	_win_match(game, 0)
	game._process(0.01)
	_check(game.hud.detail.contains("RUN NOT SAVED") and game.run.beaten.size() == 1, "A failed save must show, and the run must go on.")
	game.free()

## Every beaten fighter must come into view, and only the near ones may load.
func _check_large_congratulations() -> void:
	var beaten: Array[FighterDefinition] = []
	for index in range(LARGE_ROSTER):
		var fighter := FighterDefinition.new()
		fighter.portrait_path = "portrait_%d" % index
		beaten.append(fighter)
	var screen := CongratulationsScreen.new()
	get_root().add_child(screen)
	screen.setup(ArtLoader.new())
	screen.open(beaten[0], beaten)
	_check(screen.scrolls(), "A large roster must scroll.")
	var seen: Dictionary = {}
	var requested := screen.portrait_paths()
	var ticks := 0
	while ticks < 20000 and (seen.size() < LARGE_ROSTER or screen._scroll > 50.0):
		ticks += 1
		if screen.step(0.05, 0.0, ""):
			requested = screen.portrait_paths()
			_check(requested.size() <= 7 * CongratulationsScreen.MAX_COLUMNS, "Only the portraits near the view may load, not %d." % requested.size())
		for row in range(screen._first_row(), screen._last_row() + 1):
			for profile in screen._row_profiles(row):
				seen[profile] = true
				if not requested.has(profile.portrait_path):
					_check(false, "A portrait in view was not requested.")
	_check(seen.size() == LARGE_ROSTER, "The scroll must show all %d fighters, not %d." % [LARGE_ROSTER, seen.size()])
	_check(ticks < 20000, "The scroll must start again after the last fighter.")
	screen.step(1.0, 1.0, "")
	var lower := screen._scroll
	screen.step(0.1, -1.0, "")
	_check(screen._scroll < lower, "Up must scroll back.")
	for count in [1, 2, 5, 11, 40]:
		screen.open(beaten[0], beaten.slice(0, count))
		var listed := 0
		for row in range(screen._rows()):
			listed += screen._row_profiles(row).size()
		_check(listed == count, "The grid must hold all %d fighters." % count)
	screen.free()

func _check_solo_losses() -> void:
	var game := _open_solo_select()
	_tap(game, "ed_confirm")
	var opponent := game._selected_profile(1)
	for left in [2, 1, 0]:
		_reach_match(game)
		_win_match(game, 1)
		_check(game.run.continues == left and not game.run_over, "A loss must use one continue.")
		_tap_key(game, KEY_R)
		_check(game.match_over, "R must not give a free retry in a run.")
		_tap(game, "ed_change_stage")
		_tap(game, "ed_open_select")
		_tap(game, "ed_toggle_mode")
		_tap(game, "ed_cancel")
		_check(game.match_over and game.cpu_enabled and game.run.continues == left, "Cancel in character select must keep the run as it was.")
		_tap(game, "ed_advance")
		_check(game._selected_profile(1) == opponent and _shows_right_home_stage(game), "A continue must bring back the same opponent at home.")
	_reach_match(game)
	_win_match(game, 1)
	_check(game.run_over and game.winner_text == "GAME OVER", "A loss without a continue must end the run.")
	_tap(game, "ed_advance")
	_check(game.screen == MatchController.Screen.SELECT and game.run == null, "Game over must lead to character select.")
	_tap(game, "ed_toggle_mode")
	_tap(game, "ed_start_match")
	_reach_match(game)
	_check(game.run == null and not game.cpu_enabled, "Local versus must not start a run.")
	_win_match(game, 0)
	_tap(game, "ed_advance")
	_check(game.screen == MatchController.Screen.MATCH and not game.match_over, "Local versus must keep the rematch.")
	game.free()

func _tap_key(game: MatchController, keycode: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		game._process(0.01)

## Plays from the title to a rematch with joypad events only.
func _check_gamepad_flow() -> void:
	var game := _new_game()
	get_root().add_child(game)
	game.set_process(false)
	_check(_shows_right_home_stage(game), "The game must open on the right fighter's home stage.")
	_tap_pad(game, 0, JOY_BUTTON_A)
	_tap_pad(game, 0, JOY_BUTTON_START)
	_check(game.screen == MatchController.Screen.SELECT, "A and Start must open character select.")
	var picks := game.selected_roster_indices.duplicate()
	_tap_pad(game, 0, JOY_BUTTON_DPAD_RIGHT)
	_check(game.selected_roster_indices[0] != picks[0] and game.selected_roster_indices[1] == picks[1], "The D-pad must change the player's fighter.")
	_tap_pad(game, 0, JOY_BUTTON_DPAD_LEFT)
	_tap_pad(game, 0, JOY_BUTTON_DPAD_DOWN)
	_check(game.selected_roster_indices[0] == picks[0] and game.selected_roster_indices[1] != picks[1], "A solo player must pick the CPU opponent with the D-pad.")
	_tap_pad(game, 0, JOY_BUTTON_DPAD_UP)
	_tap_pad(game, 0, JOY_BUTTON_RIGHT_STICK)
	_check(not game.cpu_enabled, "The right stick click must select local versus.")
	_tap_pad(game, 0, JOY_BUTTON_DPAD_DOWN)
	_check(game.selected_roster_indices == picks, "Player one must not change player two's fighter in local versus.")
	_tap_pad(game, 0, JOY_BUTTON_A)
	_check(game.screen == MatchController.Screen.SELECT and game.players_ready == [true, false], "Local versus must wait for both players to lock in.")
	_tap_pad(game, 0, JOY_BUTTON_DPAD_RIGHT)
	_check(game.selected_roster_indices == picks, "A locked-in player must not change fighter.")
	_tap_pad(game, 1, JOY_BUTTON_B)
	_check(game.screen == MatchController.Screen.SELECT and not game.players_ready.has(true), "Cancel must unlock the players before it leaves the screen.")
	_tap_pad(game, 0, JOY_BUTTON_A)
	_tap_pad(game, 1, JOY_BUTTON_A)
	_check(game.screen == MatchController.Screen.VERSUS, "A must confirm the fighters.")
	_check(_shows_right_home_stage(game), "The match must use the right fighter's home stage.")
	_pad_button(0, JOY_BUTTON_A, true)
	game._process(0.01)
	game._process(0.01)
	_check(game.screen == MatchController.Screen.MATCH and game.fighters[0].grounded, "A held confirm button must not make the fighter jump.")
	_pad_button(0, JOY_BUTTON_A, false)
	game._process(0.01)
	for slot in range(2):
		_check_pad_fighter(game, slot)
	_check(game._special_key(1) == "G" and game._special_key(2) == "L", "The special move hint must show each player's own key.")
	for device in range(2):
		var before := game.backdrop.definition
		_tap_pad(game, device, JOY_BUTTON_RIGHT_SHOULDER)
		game._finish_art()
		_check(game.backdrop.definition != before, "The right shoulder button must change the scene.")
	_pad_button(0, JOY_BUTTON_B, true)
	game._process(0.01)
	game.fighters[1].position.x = 1220.0
	game.fighters[1].take_damage(1000, 0.0)
	game._process(0.01)
	_check(game.screen == MatchController.Screen.MATCH, "B must duck during a round, and a held B must not leave the round result.")
	_pad_button(0, JOY_BUTTON_B, false)
	_check(game.round_finished and game.round_wins == [1, 0], "A knockout must win the round.")
	game._process(1.0)
	_check(game.fighters[1].position.x <= 1280.0 - ExecutiveFighter.DOWN_MARGIN, "A knocked-out fighter must stay in view.")
	_check(game.hud.visible and game.hud.result == game.winner_text and not game.hud.prompt.is_empty(), "The display must show the round result and the next step.")
	_tap_pad(game, 0, JOY_BUTTON_A)
	_check(game.round_finished, "A must not skip the round result.")
	_tap_pad(game, 0, JOY_BUTTON_B)
	_check(game.screen == MatchController.Screen.SELECT, "B must open character select from the round result.")
	_tap_pad(game, 0, JOY_BUTTON_B)
	_check(game.screen == MatchController.Screen.MATCH and game.round_finished, "B must return to the round result.")
	_tap_pad(game, 1, JOY_BUTTON_START)
	_check(game.round_number == 2 and not game.round_finished, "Start must begin the next round.")
	game._finish_round(0)
	_tap_pad(game, 0, JOY_BUTTON_START)
	_check(game.round_number == 1 and game.round_wins == [0, 0] and not game.match_over, "Start must begin a rematch after the match.")
	_pad_stick(0, JOY_AXIS_LEFT_X, 1.0)
	_pad_button(0, JOY_BUTTON_B, true)
	_tap_pad(game, 0, JOY_BUTTON_BACK)
	_check(game.screen == MatchController.Screen.SELECT, "Back must open character select.")
	_check(game.selected_roster_indices == picks, "A stick held from the match must not change the fighter.")
	_pad_stick(0, JOY_AXIS_LEFT_X, 0.0)
	_pad_button(0, JOY_BUTTON_B, false)
	game._process(0.01)
	_tap_pad(game, 0, JOY_BUTTON_B)
	_check(game.screen == MatchController.Screen.MATCH, "B must return to the match.")
	_tap_pad(game, 0, JOY_BUTTON_BACK)
	for slot in range(2):
		for tap in range(posmod(picks[slot] - picks[1 - slot], game.roster.size())):
			_tap_pad(game, slot, JOY_BUTTON_DPAD_LEFT)
	_tap_pad(game, 0, JOY_BUTTON_A)
	_tap_pad(game, 1, JOY_BUTTON_A)
	_check(game.selected_roster_indices[1] == picks[0] and _shows_right_home_stage(game), "The scene must follow the right fighter when the sides swap.")
	await process_frame
	game.free()

func _shows_right_home_stage(game: MatchController) -> bool:
	game._finish_art()
	return game.backdrop.definition.stage_id == game._selected_profile(1).home_stage_id

func _check_pad_fighter(game: MatchController, slot: int) -> void:
	var fighter := game.fighters[slot]
	_disable_audio(fighter)
	var label := "Player %d" % (slot + 1)
	var away := -fighter.facing
	var start := fighter.position.x
	_pad_stick(slot, JOY_AXIS_LEFT_X, away)
	game._process(0.02)
	_check((fighter.position.x - start) * away > 0.0, label + " must walk with the left stick.")
	_pad_stick(slot, JOY_AXIS_LEFT_Y, 0.35)
	game._process(0.01)
	_check(not fighter.crouching, label + " must not duck on a slight stick tilt.")
	_pad_stick(slot, JOY_AXIS_LEFT_Y, 1.0)
	game._process(0.01)
	_check(fighter.crouching and fighter.blocking, label + " must block with the stick held down and away.")
	_pad_stick(slot, JOY_AXIS_LEFT_X, 0.0)
	_pad_stick(slot, JOY_AXIS_LEFT_Y, 0.0)
	_tap_pad(game, slot, JOY_BUTTON_X)
	_check(fighter.attack_time > 0.0, label + " must strike with X.")
	fighter.attack_time = 0.0
	fighter.attack_cooldown = 0.0
	_tap_pad(game, slot, JOY_BUTTON_Y)
	_check(fighter.special_cooldown > 0.0, label + " must use the signature move with Y.")
	fighter.attack_time = 0.0
	fighter.hurt_time = 0.0
	_pad_stick(slot, JOY_AXIS_LEFT_Y, -1.0)
	game._process(0.01)
	_check(not fighter.grounded, label + " must jump with the stick held up.")
	_pad_stick(slot, JOY_AXIS_LEFT_Y, 0.0)
	game._process(1.5)
	game._process(1.5)

func _pad_button(device: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _pad_stick(device: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap_pad(game: MatchController, device: int, button: JoyButton) -> void:
	_pad_button(device, button, true)
	game._process(0.01)
	_pad_button(device, button, false)
	game._process(0.01)

func _tap(game: MatchController, action: String) -> void:
	Input.action_press(action)
	game._process(0.01)
	Input.action_release(action)
	game._process(0.01)

func _check_parallax_coverage(stages: Array[StageDefinition]) -> void:
	for stage in stages:
		for layer in stage.background_layers:
			if layer.repeat_horizontally or layer.scroll_speed.x != 0.0:
				continue
			var left := layer.position.x + absf(layer.parallax_shift)
			var right := layer.position.x + layer.texture.get_width() * layer.scale.x - absf(layer.parallax_shift)
			_check(left <= 0.0 and right >= 1280.0, "Parallax must not uncover the edge of a %s layer." % stage.stage_id)

func _check_fighter_art(profile: FighterDefinition) -> void:
	_check(load(profile.portrait_path) is Texture2D, "%s needs a portrait." % profile.display_name)
	var sheet := load(profile.sprite_sheet_path) as Texture2D
	_check(sheet != null, "%s needs a sprite sheet." % profile.display_name)
	if sheet == null:
		return
	var cell := Vector2i(ExecutiveFighter.CELL_SIZE)
	var rows := ceili(float(ExecutiveFighter.Pose.size()) / ExecutiveFighter.SHEET_COLUMNS)
	_check(Vector2i(sheet.get_size()) == Vector2i(cell.x * ExecutiveFighter.SHEET_COLUMNS, cell.y * rows), "%s's sheet must hold one cell for each pose." % profile.display_name)
	var image := sheet.get_image()
	for pose in ExecutiveFighter.Pose.values():
		var origin := Vector2i(pose % ExecutiveFighter.SHEET_COLUMNS, pose / ExecutiveFighter.SHEET_COLUMNS) * cell
		_check(not image.get_region(Rect2i(origin, cell)).is_invisible(), "%s's pose %d must have art." % [profile.display_name, pose])
	_check_poses(profile)

func _check_poses(profile: FighterDefinition) -> void:
	var actor := FighterActor.new() as ExecutiveFighter
	get_root().add_child(actor)
	actor.setup(profile, 1, Vector2(400, 594), 1.0)
	_disable_audio(actor)
	var pose := ExecutiveFighter.Pose
	actor.step(0.016, 0.0, false, false, false, false, null)
	_check(actor.current_pose() == pose.INTRO, "A round must start with the intro pose.")
	actor.step(0.016, 1.0, false, false, false, false, null)
	_check(actor.current_pose() in ExecutiveFighter.WALK_CYCLE, "Moving must show a walk pose.")
	actor.step(0.016, 0.0, false, true, false, false, null)
	_check(actor.current_pose() == pose.CROUCH, "Ducking must show the crouch pose.")
	actor.step(0.016, -1.0, false, true, false, false, null)
	_check(actor.current_pose() == pose.BLOCK, "Ducking away must show the block pose.")
	actor.step(0.016, 0.0, false, false, true, false, null)
	actor.step(0.1, 0.0, false, false, false, false, null)
	_check(actor.current_pose() == pose.KICK_2, "A strike must show the kick pose.")
	actor.step(0.5, 0.0, false, false, false, false, null)
	actor.step(0.016, 0.0, false, false, true, false, null)
	actor.step(0.1, 0.0, false, false, false, false, null)
	_check(actor.current_pose() == pose.PUNCH_2, "The next strike must be a punch.")
	actor.step(0.5, 0.0, false, false, false, true, null)
	_check(actor.current_pose() == pose.SPECIAL_1, "A signature move must start with its wind-up.")
	actor.step(0.2, 0.0, false, false, false, false, null)
	_check(actor.current_pose() == pose.SPECIAL_2, "A signature move must show its release.")
	actor.step(0.5, 0.0, true, false, false, false, null)
	actor.step(0.016, 0.0, true, false, false, false, null)
	_check(actor.current_pose() == pose.JUMP, "An airborne fighter must show the jump pose.")
	actor.celebrating = true
	actor.rest(2.0)
	_check(actor.grounded and actor.current_pose() == pose.WIN_2, "The winner must land and celebrate.")
	actor.celebrating = false
	actor.take_damage(5, 0.0)
	_check(actor.current_pose() == pose.GUT_HIT, "A light hit must show the gut-hit pose.")
	actor.take_damage(20, 0.0)
	_check(actor.current_pose() == pose.HURT, "A heavy hit must show the stumble pose.")
	actor.take_damage(5, 0.0, true)
	_check(actor.current_pose() == pose.BLOCK, "A blocked hit must keep the guard up.")
	actor.rest(1.0)
	actor.health = roundi(profile.max_health * ExecutiveFighter.TIRED_HEALTH)
	_check(actor.current_pose() in [pose.TIRED_1, pose.TIRED_2], "Low health must show the tired stance.")
	actor.defeated = true
	_check(actor.current_pose() == pose.DEFEATED, "The loser on time must look defeated.")
	actor.take_damage(1000, 0.0)
	actor.rest(0.1)
	_check(actor.current_pose() == pose.FALLING, "A knockout must start with a fall.")
	actor.rest(1.0)
	_check(actor.current_pose() == pose.KNOCKED_OUT, "A knocked-out fighter must lie down.")
	actor.free()

func _check_special_behaviors(obama: FighterDefinition, trump: FighterDefinition) -> void:
	var arena := Node2D.new()
	get_root().add_child(arena)
	var replacement_sound := AudioStreamWAV.new()
	var replacement_move := obama.special_move.duplicate() as SpecialMoveDefinition
	replacement_move.sound = replacement_sound
	var sound_profile := obama.duplicate() as FighterDefinition
	sound_profile.special_move = replacement_move
	var sound_actor := FighterActor.new() as ExecutiveFighter
	arena.add_child(sound_actor)
	sound_actor.setup(sound_profile, 1, Vector2(100, 594), 1.0)
	_check(sound_actor._special_sound.stream == replacement_sound, "A move resource must replace the generated cue with an assigned AudioStream.")
	var obama_actor := FighterActor.new() as ExecutiveFighter
	var target := FighterActor.new() as ExecutiveFighter
	arena.add_child(obama_actor)
	arena.add_child(target)
	obama_actor.setup(obama, 1, Vector2(100, 594), 1.0)
	target.setup(trump, 2, Vector2(220, 594), -1.0)
	_check(obama_actor._make_tone(obama.special_move.effect_color).data.size() > 0, "A fallback move cue must have audio samples.")
	_disable_audio(obama_actor)
	_disable_audio(sound_actor)
	target.step(0.016, 1.0, false, true, false, false, obama_actor)
	_check(target.blocking, "Holding duck and moving away must enter block state.")
	obama_actor.step(0.016, 0.0, false, false, false, true, target)
	var blocked_sweep_damage := ceili(float(obama.special_move.damage) * 0.28)
	_check(target.health == trump.max_health - blocked_sweep_damage, "A block must reduce Obamacare Sweep damage.")
	var trump_actor := FighterActor.new() as ExecutiveFighter
	var obama_target := FighterActor.new() as ExecutiveFighter
	arena.add_child(trump_actor)
	arena.add_child(obama_target)
	trump_actor.setup(trump, 2, Vector2(100, 594), 1.0)
	obama_target.setup(obama, 1, Vector2(220, 594), -1.0)
	_disable_audio(trump_actor)
	trump_actor.step(0.1, 0.0, false, false, false, true, obama_target)
	_check(obama_target.health == obama.max_health - trump.special_move.damage, "MAGA Attack must travel as a projectile.")
	var controller := MatchController.new()
	controller._register_controls()
	_check(InputMap.has_action("ed_p1_attack") and InputMap.action_get_events("ed_p1_attack").size() >= 2, "Player one must have keyboard and gamepad attack inputs.")
	_check(InputMap.has_action("ed_p2_special") and InputMap.action_get_events("ed_p2_special").size() >= 2, "Player two must have keyboard and gamepad special inputs.")
	_check(InputMap.action_get_events("ed_confirm").size() == 5, "Selection confirmation must accept Enter, and A or Start on both gamepads.")
	Input.action_press("ed_p1_right")
	_check(controller._read_player_one().direction > 0.0, "Player movement must read the shared keyboard and gamepad action map.")
	Input.action_release("ed_p1_right")
	controller.fighters.append(obama_actor)
	controller.fighters.append(trump_actor)
	obama_actor.position.x = 100.0
	trump_actor.position.x = 120.0
	controller._resolve_grounded_spacing()
	_check(absf(trump_actor.position.x - obama_actor.position.x) >= 64.0, "Grounded fighters must not overlap.")
	obama_actor.position.x = 100.0
	trump_actor.position.x = 120.0
	trump_actor.grounded = false
	controller._resolve_grounded_spacing()
	_check(absf(trump_actor.position.x - obama_actor.position.x) < 64.0, "Airborne fighters must keep cross-up movement.")
	trump_actor.grounded = true
	trump_actor.position.x = 400.0
	var approach_input := controller._read_player_two()
	_check(approach_input.direction == -1.0, "The CPU must approach from long range.")
	trump_actor.position.x = 100.0
	controller.elapsed = 4.0
	var cpu_input := controller._read_player_two()
	_check(controller.cpu_enabled, "The opening match must be ready for a solo player.")
	_check(cpu_input.attack and cpu_input.special, "The CPU must attack when the opponent is in range.")
	_check(controller._time_winner() == -1, "A tied timer must produce a drawn round.")
	trump_actor.health -= 10
	_check(controller._time_winner() == 0, "A timer decision must go to the fighter with more health.")
	controller._finish_round(0)
	_check(controller.round_wins[0] == 1 and not controller.match_over, "The first round win must keep the match alive.")
	controller.roster.append(obama)
	controller.roster.append(trump)
	controller.selected_roster_indices = [0, 1]
	controller._start_next_round()
	_check(controller.round_number == 2 and not controller.round_finished and controller.fighters.size() == 2, "Enter must start a fresh next round with the same roster.")
	controller._finish_round(0)
	_check(controller.round_wins[0] == 2 and controller.match_over, "Two round wins must end the match.")
	controller._reset_match()
	_check(controller.round_wins == [0, 0] and controller.round_number == 1 and not controller.match_over, "A rematch must reset the complete set score.")
	controller.free()
	arena.free()

func _disable_audio(fighter: ExecutiveFighter) -> void:
	fighter._special_sound.free()
	fighter._special_sound = null

func _check(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		push_error(message)

