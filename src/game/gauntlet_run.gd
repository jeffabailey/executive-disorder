class_name GauntletRun
extends RefCounted
## The rules of a solo run: beat every other fighter, with limited continues.
## It knows only fighter IDs. It must not use nodes, input, files, or the
## catalog. docs/architecture/gauntlet_run.qnt is the checked model of it.

const BASE_CONTINUES := 3
## A longer run gets one more continue for each group of this many opponents.
const OPPONENTS_PER_CONTINUE := 10

var player: StringName
var beaten: Array[StringName] = []
## The opponents still to beat, in order. The first is the current one.
var remaining: Array[StringName] = []
var continues := 0

## The picked opponent is first; the others follow in random order.
static func start(player_id: StringName, first: StringName, roster: Array[StringName], rng: RandomNumberGenerator) -> GauntletRun:
	var run := GauntletRun.new()
	run.player = player_id
	for fighter_id in roster:
		if fighter_id != player_id and fighter_id != first:
			run.remaining.append(fighter_id)
	_shuffle(run.remaining, rng)
	run.remaining.push_front(first)
	run.continues = BASE_CONTINUES + run.remaining.size() / OPPONENTS_PER_CONTINUE
	return run

func record_win() -> void:
	beaten.append(remaining.pop_front())

## Uses a continue. Returns false when there is none left: the run is over.
func record_loss() -> bool:
	if continues == 0:
		return false
	continues -= 1
	return true

## Makes a saved run agree with the present roster: fighters who left are
## dropped, and new ones join the end. Returns false when the player's own
## fighter left, because the run cannot go on.
func reconcile(roster: Array[StringName], rng: RandomNumberGenerator) -> bool:
	if not roster.has(player):
		return false
	var present := func(fighter_id: StringName) -> bool: return roster.has(fighter_id)
	beaten = beaten.filter(present)
	remaining = remaining.filter(present)
	var added := roster.filter(func(fighter_id: StringName) -> bool:
		return fighter_id != player and not beaten.has(fighter_id) and not remaining.has(fighter_id))
	_shuffle(added, rng)
	remaining.append_array(added)
	return true

func to_data() -> Dictionary:
	return {"player": player, "beaten": beaten, "remaining": remaining, "continues": continues}

## Returns null when the data is not a possible run.
static func from_data(data: Dictionary) -> GauntletRun:
	var run := GauntletRun.new()
	var seen: Dictionary = {}
	if not data.get("player") is String or not _is_whole_number(data.get("continues")):
		return null
	run.player = StringName(data["player"])
	run.continues = int(data["continues"])
	seen[run.player] = true
	for part: Array in [["beaten", run.beaten], ["remaining", run.remaining]]:
		if not data.get(part[0]) is Array:
			return null
		for fighter_id in data[part[0]]:
			if not fighter_id is String or seen.has(StringName(fighter_id)):
				return null
			seen[StringName(fighter_id)] = true
			part[1].append(StringName(fighter_id))
	return run

static func _is_whole_number(value: Variant) -> bool:
	return (value is float or value is int) and value >= 0 and value == floorf(value)

func is_complete() -> bool:
	return remaining.is_empty()

func opponent_count() -> int:
	return beaten.size() + remaining.size()

## Array.shuffle cannot use a seeded generator, and tests need one.
static func _shuffle(ids: Array[StringName], rng: RandomNumberGenerator) -> void:
	for last in range(ids.size() - 1, 0, -1):
		var other := rng.randi_range(0, last)
		var moved := ids[last]
		ids[last] = ids[other]
		ids[other] = moved
