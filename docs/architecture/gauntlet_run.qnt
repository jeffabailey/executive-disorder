// Solo run ("gauntlet") rules, with a save file, crashes, and roster changes.
// Atoms map to src/game/gauntlet_run.gd and src/game/gauntlet_save.gd (see brief.md).
module gauntlet_run {
  type Phase = NoRun | Fighting | LossPrompt | Complete | GameOver

  // The game's catalog can change only between launches.
  pure val ALL: Set[int] = Set(1, 2, 3, 4)
  pure def startContinues(opponents: int): int = 3 + opponents / 10

  type Run = { player: int, beaten: List[int], remaining: List[int], continues: int }
  val EMPTY: Run = { player: 0, beaten: [], remaining: [], continues: 0 }

  var roster: Set[int]
  var phase: Phase
  var live: Run
  var saved: Run       // EMPTY means that there is no save file
  var losses: int      // ghost: losses since the run started
  var allowed: int     // ghost: continues given at the start

  pure def members(l: List[int]): Set[int] = l.indices().map(i => l[i])
  pure def distinct(l: List[int]): bool = members(l).size() == l.length()
  pure def keep(l: List[int], ok: Set[int]): List[int] = l.select(x => ok.contains(x))
  // At most three opponents. Written out because Apalache cannot read allListsUpTo.
  pure def orders(s: Set[int]): Set[List[int]] =
    Set([])
      .union(ALL.map(a => [a]))
      .union(tuples(ALL, ALL).map(((a, b)) => [a, b]))
      .union(tuples(ALL, ALL, ALL).map(((a, b, c)) => [a, b, c]))
      .filter(l => l.length() == s.size() and members(l) == s)

  action init = all {
    roster' = ALL,
    phase' = NoRun,
    live' = EMPTY,
    saved' = EMPTY,
    losses' = 0,
    allowed' = 0,
  }

  // The picked opponent is first; the others follow in any order.
  action startRun = all {
    phase == NoRun,
    nondet p = roster.oneOf()
    nondet first = roster.exclude(Set(p)).oneOf()
    nondet rest = orders(roster.exclude(Set(p, first))).oneOf()
    val r = { player: p, beaten: [], remaining: [first].concat(rest), continues: startContinues(roster.size() - 1) }
    all { live' = r, saved' = r, losses' = 0, allowed' = r.continues },
    phase' = Fighting,
    roster' = roster,
  }

  // The state change and its save are one step: record_win().
  action winMatch = all {
    phase == Fighting,
    val r = { ...live, beaten: live.beaten.append(live.remaining.head()), remaining: live.remaining.tail() }
    all {
      live' = r,
      saved' = r,
      phase' = if (r.remaining == []) Complete else Fighting,
    },
    roster' = roster, losses' = losses, allowed' = allowed,
  }

  // The loss costs a continue at once, before the prompt: record_loss().
  action loseMatch = all {
    phase == Fighting,
    if (live.continues > 0) {
      val r = { ...live, continues: live.continues - 1 }
      all { live' = r, saved' = r, phase' = LossPrompt }
    } else all { live' = live, saved' = EMPTY, phase' = GameOver },
    losses' = losses + 1,
    roster' = roster, allowed' = allowed,
  }

  action retry = all {
    phase == LossPrompt,
    phase' = Fighting,
    live' = live, saved' = saved, roster' = roster, losses' = losses, allowed' = allowed,
  }

  action leaveEnd = all {
    or { phase == Complete, phase == GameOver },
    phase' = NoRun, live' = EMPTY, saved' = EMPTY,
    roster' = roster, losses' = losses, allowed' = allowed,
  }

  // The game closes or crashes at any time; the next launch may have another roster.
  action relaunch = all {
    nondet newRoster = ALL.powerset().filter(s => s.size() >= 2).oneOf()
    roster' = newRoster,
    phase' = NoRun, live' = EMPTY,
    saved' = saved, losses' = losses, allowed' = allowed,
  }

  // Resume makes the saved run agree with the present roster: reconcile().
  action resume = all {
    phase == NoRun,
    saved != EMPTY,
    roster.contains(saved.player),
    val known = members(saved.beaten).union(members(saved.remaining)).union(Set(saved.player))
    nondet added = orders(roster.exclude(known)).oneOf()
    val r = { ...saved, beaten: keep(saved.beaten, roster), remaining: keep(saved.remaining, roster).concat(added) }
    all {
      live' = r, saved' = r,
      phase' = if (r.remaining == []) Complete else Fighting,
    },
    roster' = roster, losses' = losses, allowed' = allowed,
  }

  // The player's fighter is gone from the roster: the save is discarded.
  action discard = all {
    phase == NoRun,
    saved != EMPTY,
    not(roster.contains(saved.player)),
    saved' = EMPTY, phase' = phase, live' = live, roster' = roster, losses' = losses, allowed' = allowed,
  }

  action step = any { startRun, winMatch, loseMatch, retry, leaveEnd, relaunch, resume, discard }

  val active = phase == Fighting or phase == LossPrompt or phase == Complete

  // Each roster fighter is the player, beaten, or remaining: exactly one of them.
  val partition = active implies and {
    distinct(live.beaten.concat(live.remaining)),
    not(members(live.beaten.concat(live.remaining)).contains(live.player)),
    members(live.beaten.concat(live.remaining)).union(Set(live.player)) == roster,
  }
  // Congratulations only when every other fighter is beaten.
  val completeMeansAll = phase == Complete implies members(live.beaten) == roster.exclude(Set(live.player))
  // A relaunch never gives back a continue.
  val noFreeContinue = active implies live.continues + losses == allowed
  // No active run is ahead of its save file.
  val savedIsCurrent = active implies saved == live
  val fightHasOpponent = (phase == Fighting or phase == LossPrompt) implies live.remaining != []

  // Witness: must be violated, which shows that a complete run is reachable.
  val neverComplete = phase != Complete
}
