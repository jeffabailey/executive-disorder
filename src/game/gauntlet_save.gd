class_name GauntletSave
extends RefCounted
## Keeps one solo run on disk. Tests and recordings must set their own path, so
## that they never change the run of a player.

const VERSION := 1

var path := "user://gauntlet.json"

func exists() -> bool:
	return FileAccess.file_exists(path)

## The saved run, or null when there is none that can be used.
func load_run() -> GauntletRun:
	if not exists():
		return null
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) == OK and parser.data is Dictionary and parser.data.get("version") == VERSION:
		var run := GauntletRun.from_data(parser.data)
		if run != null:
			return run
	push_warning("The saved run cannot be used, so the game ignores it: %s" % path)
	return null

## Writes a second file and renames it, so a crash leaves the old or the new run.
func store(run: GauntletRun) -> bool:
	var data := run.to_data()
	data["version"] = VERSION
	var draft := path + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	return written and DirAccess.rename_absolute(draft, path) == OK

func clear() -> void:
	if exists():
		DirAccess.remove_absolute(path)
