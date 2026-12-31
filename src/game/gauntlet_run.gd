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
