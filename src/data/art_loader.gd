class_name ArtLoader
extends RefCounted
## Loads sprite sheets, portraits, and stages on a thread, and holds only the
## art that the current screen asked for. The roster can be much larger than
## memory, so nothing else may keep references to art that is not on screen.

## Few loads at once, so a player who scrolls fast does not fill the memory.
const MAX_LOADS := 2
const WAIT_LIMIT_MSEC := 30000

var _wanted: Array[String] = []
var _loading: Array[String] = []
## Path to resource; null marks a path that could not be loaded.
var _loaded: Dictionary = {}

## Replaces the wanted art: starts to load what is missing and releases the rest.
func keep(paths: Array[String]) -> void:
	_wanted.clear()
	for path in paths:
		if not path.is_empty() and not _wanted.has(path):
			_wanted.append(path)
	for path in _loaded.keys():
		if not _wanted.has(path):
			_loaded.erase(path)
	poll()

## Collects finished loads and starts the next ones. Call it on each frame.
func poll() -> void:
	for path in _loading.duplicate():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_collect(path)
	for path in _wanted:
		if _loading.size() >= MAX_LOADS:
			return
		if not _loaded.has(path) and not _loading.has(path):
			_start(path)

## Waits until all the wanted art is here.
func finish() -> void:
	_wait_until(is_settled)

## Releases everything, also the loads that are not finished.
func release() -> void:
	keep([])
	_wait_until(_loading.is_empty)

func is_settled() -> bool:
	return _wanted.all(func(path: String) -> bool: return _loaded.has(path))

## True while wanted art is on its way; a path that failed is not loading.
func is_loading(path: String) -> bool:
	return _wanted.has(path) and not _loaded.has(path)

func texture(path: String) -> Texture2D:
	return _loaded.get(path) as Texture2D

func stage(path: String) -> StageDefinition:
	return _loaded.get(path) as StageDefinition

func _start(path: String) -> void:
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
		_loading.append(path)
	else:
		push_error("Could not load art: %s" % path)
		_loaded[path] = null

## Polls, because Godot runs deferred calls while load_threaded_get blocks, and
## one of them could call this loader again and collect the same load.
func _wait_until(done: Callable) -> void:
	var limit := Time.get_ticks_msec() + WAIT_LIMIT_MSEC
	poll()
	while not done.call():
		if Time.get_ticks_msec() > limit:
			push_error("Art took too long to load: %s" % [_loading])
			return
		OS.delay_msec(1)
		poll()

func _collect(path: String) -> void:
	_loading.erase(path)
	var resource := ResourceLoader.load_threaded_get(path)
	if _wanted.has(path):
		_loaded[path] = resource
