# ADR-001: Load fighter and stage art on demand

**Status:** Accepted (2026-12-30)

## Context

The game must scale to hundreds of fighters. `ContentCatalog.fighters()` loads each `FighterDefinition`. The definition points directly to its sprite sheet, portrait, and home stage, so Godot loads all the art at startup.

Measured on Godot 4.8, headless, on this checkout:

| Case | Load time | Memory |
| --- | --- | --- |
| All 6 fighters and stages (now) | 801 ms | 509 MB |
| One fighter with its stage | 103 to 115 ms | 85 MB |
| The same, after its references are released | | 0.1 MB |
| 300 definitions that hold paths, not textures | 39 ms | 0.9 MB |

At 85 MB each, 300 fighters need about 25 GB (calculated, not measured).

## Decision

1. `FighterDefinition` holds light references: `sprite_sheet_path`, `portrait_path`, and `home_stage_id`. These replace `sprite_sheet`, `portrait`, and `home_stage`.
2. The file name is the ID. `content/stages/yosemite_valley.tres` must have `stage_id = &"yosemite_valley"`. All present files obey this rule. The catalog rejects a fighter file that does not, and a fighter whose stage file does not exist. The smoke test checks the stage files, because loading a stage also loads its art.
3. `ContentCatalog` returns all fighter definitions and the list of stage IDs. It loads one stage only when a caller asks for it.
4. A new `ArtLoader` loads art on a thread and keeps only the art that the current screen asked for.
5. The catalog lists files with `ResourceLoader.list_directory`. Exported games rename `.tres` files, and the present `DirAccess` filter does not find the renamed files. This is from the Godot documentation; no export was tested.

## Alternatives

- **A generated index file.** Rejected: it can become out of date, and each new fighter needs one more step.
- **Read the `.tres` files as text.** Rejected: exported games store them in a binary format.
- **Keep the direct references and compress the textures.** Rejected: memory still grows with the number of fighters.

## Consequences

- Startup cost becomes almost independent of the art. Memory depends on the screen, not on the roster.
- All fighter files, the `create-fighter` skill scripts, and the smoke test must change together.
- Godot does not track a path string as a dependency. An export must include all resources, not only selected scenes.
- Art can arrive late. Each screen needs a defined view for that time (see the brief).
