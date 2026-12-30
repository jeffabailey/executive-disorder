class_name ContentCatalog
extends RefCounted
## Folder-backed content discovery. New definitions are picked up by filename;
## existing match and actor code does not need a roster-sized switch statement.

static func fighters() -> Array[FighterDefinition]:
	var result: Array[FighterDefinition] = []
	var seen_ids: Dictionary = {}
	for resource in _load_resources("res://content/fighters", "FighterDefinition"):
		var fighter := resource as FighterDefinition
		if fighter.special_move == null or fighter.home_stage == null or fighter.max_health <= 0:
			push_error("Fighter '%s' needs a move, home stage, and positive health." % fighter.fighter_id)
			continue
		var id_error := _content_id_error(fighter.fighter_id, seen_ids, "fighter")
		if id_error.is_empty():
			seen_ids[fighter.fighter_id] = true
			result.append(fighter)
		else:
			push_error(id_error)
	return result

static func stages() -> Array[StageDefinition]:
	var result: Array[StageDefinition] = []
	var seen_ids: Dictionary = {}
	for resource in _load_resources("res://content/stages", "StageDefinition"):
		var stage := resource as StageDefinition
		var id_error := _content_id_error(stage.stage_id, seen_ids, "stage")
		if id_error.is_empty():
			seen_ids[stage.stage_id] = true
			result.append(stage)
		else:
			push_error(id_error)
	return result

static func _content_id_error(content_id: StringName, seen_ids: Dictionary, content_kind: String) -> String:
	var normalized_id := str(content_id).strip_edges()
	if normalized_id.is_empty():
		return "A %s resource has an empty ID." % content_kind
	if seen_ids.has(content_id):
		return "Duplicate %s ID: %s" % [content_kind, normalized_id]
	return ""

static func _load_resources(folder: String, expected_class: String) -> Array:
	var loaded: Array = []
	var directory := DirAccess.open(folder)
	if directory == null:
		push_error("Could not read content folder: %s" % folder)
		return loaded
	var filenames := directory.get_files()
	filenames.sort()
	for filename in filenames:
		if not filename.ends_with(".tres"):
			continue
		var resource := load(folder.path_join(filename))
		if resource != null and resource.get_class() == "Resource" and resource.get_script() != null and resource.get_script().get_global_name() == expected_class:
			loaded.append(resource)
	return loaded

