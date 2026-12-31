# ADR-002: Solo mode is a saved run through the whole roster

**Status:** Accepted (2026-12-30)

## Context

In solo mode, a win must advance the player to the next fighter on that fighter's home stage, until all are beaten. A congratulations screen then shows every beaten fighter. The product owner decided on 2026-12-30:

- A loss uses one of a limited number of continues.
- The run is saved after each win.
- The opponent picked in character select is first. The others follow in random order.

## Decision

1. A `GauntletRun` object owns the rules: the player, the beaten list, the remaining list, and the continues. It has no drawing, input, or file code.
2. The fighter that the player uses is not an opponent.
3. **Continues at the start: 3, plus 1 for each 10 opponents.** That is 3 with the present roster and 32 with 300 fighters. A fixed number would make a large roster almost impossible to finish.
4. A loss costs a continue immediately, before the prompt appears, and the game saves at that time too. Without this, a player could close the game after a loss and get the continue back.
5. The save holds the remaining order, not a random seed. The order stays correct when the roster changes.
6. On resume, the save is made to agree with the present roster: removed fighters leave both lists, and new fighters join the end in random order. If the player's own fighter is gone, the save is discarded.
7. R (rematch) works only in local versus. In a run it would be a free retry.

## Alternatives

- **Put the run in `MatchController`.** Rejected: that file has 644 lines and mixes input, drawing, and match rules. The run rules need tests without a scene.
- **Save a seed and a position.** Rejected: one added or removed fighter changes the complete order.
- **A separate mode next to single matches.** Rejected: the request makes the run the solo mode, and local versus still gives single matches.

## Consequences

- A player can close the game during a match and fight that match again at no cost. Only a finished loss costs a continue.
- There is one save. A new run replaces it.
- The number of continues does not grow when fighters are added during a run.
