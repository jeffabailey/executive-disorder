class_name ContentCatalog
extends RefCounted
## Folder-backed content discovery. New definitions are picked up by filename;
## existing match and actor code does not need a roster-sized switch statement.
## The catalog loads no art: fighters name their art by path and stage ID.

const FIGHTER_FOLDER := "res://content/fighters"
const STAGE_FOLDER := "res://content/stages"

static func fighters(folder: String = FIGHTER_FOLDER) -> Array[FighterDefinition]:
	var result: Array[FighterDefinition] = []
	var seen_ids: Dictionary = {}
	for file_id in _content_ids(folder):
		var fighter := load(_content_path(folder, file_id)) as FighterDefinition
		if fighter == null:
			continue
		var error := _content_id_error(fighter.fighter_id, seen_ids, "fighter")
		if error.is_empty():
			error = _fighter_error(fighter, file_id)
		if error.is_empty():
			seen_ids[fighter.fighter_id] = true
			result.append(fighter)
		else:
			push_error(error)
	return result

## The stage IDs, from the file names. Loading a stage also loads its art.
static func stage_ids() -> Array[StringName]:
	return _content_ids(STAGE_FOLDER)

static func stage_path(stage_id: StringName) -> String:
	return _content_path(STAGE_FOLDER, stage_id)

static func _fighter_error(fighter: FighterDefinition, file_id: StringName) -> String:
	if fighter.fighter_id != file_id:
		return "Fighter '%s' must be in the file %s.tres, not %s.tres." % [fighter.fighter_id, fighter.fighter_id, file_id]
	if fighter.special_move == null or fighter.max_health <= 0:
		return "Fighter '%s' needs a move and positive health." % fighter.fighter_id
	if not ResourceLoader.exists(stage_path(fighter.home_stage_id)):
		return "Fighter '%s' needs a home stage: there is no %s." % [fighter.fighter_id, stage_path(fighter.home_stage_id)]
	return ""

static func _content_id_error(content_id: StringName, seen_ids: Dictionary, content_kind: String) -> String:
	var normalized_id := str(content_id).strip_edges()
	if normalized_id.is_empty():
		return "A %s resource has an empty ID." % content_kind
	if seen_ids.has(content_id):
		return "Duplicate %s ID: %s" % [content_kind, normalized_id]
	return ""

static func _content_path(folder: String, content_id: StringName) -> String:
	return folder.path_join("%s.tres" % content_id)

## ResourceLoader also finds the files of an exported game, which are renamed.
static func _content_ids(folder: String) -> Array[StringName]:
	var filenames := ResourceLoader.list_directory(folder)
	if filenames.is_empty():
		push_error("Could not find content in the folder: %s" % folder)
	filenames.sort()
	var ids: Array[StringName] = []
	for filename in filenames:
		if filename.ends_with(".tres"):
			ids.append(StringName(filename.get_basename()))
	return ids
