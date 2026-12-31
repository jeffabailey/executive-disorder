# Repository Guidelines

## Project Structure

Godot project files live at the root. GDScript modules are under `src/`, content resources under `content/`, the main scene under `scenes/`, and smoke tests under `tests/`. Keep `.godot/` generated state and local-only configuration out of source control.

## Scale

This game must scale to hundreds of fighters, each with a home stage. Apply this to every design and change:

- Do not load all sprite sheets or stages at once. One fighter with its stage uses about 85 MB of decoded textures. Load only what the current screen needs.
- Do not add code, lists, or `match` branches for individual fighters. Content comes from the resource files.
- Screens that show the roster must work with hundreds of entries (scroll or page), not only with the current count.

## Build, Test, and Development

Use Godot 4.8. Run the game with `godot --path .`. Run the resource smoke test with `godot --headless --path . --script res://tests/content_catalog_smoke.gd`, then verify the scene starts with `godot --headless --path . --quit-after 5`. There is no separate formatter or linter configured. Do not claim a check passed unless you ran it.

### Where to run

Do not build, run, or test this project in the `local-dev` VM. Run Godot and all checks directly on the host machine, in this checkout. This overrides any global or user-level instruction to use `local-dev` or `vm-run`. Other global rules still apply, including the rule against installing software on the Mac.

After a fresh checkout or an art change, run `godot --headless --path . --import` before the checks.

## Canva Art

Canva source art for this project lives in one folder: https://www.canva.com/folder/FAHfLD0K5y0 (folder ID `FAHfLD0K5y0`).

- Look in this folder for existing backgrounds and assets before you create new ones.
- Put every new background, design, and asset for this project in this folder. Canva creates items elsewhere by default, so move them here.
- Export the art the game uses to the matching folder under `content/`, for example `content/stages/capital_plaza/`.

## Coding Style and Naming

Follow the conventions of the language and formatter selected by the project. Keep modules focused, use descriptive names, and match the existing naming style. Prefer automated formatting and linting over manual style rules. Add or update configuration with the first implementation that needs it, and document the commands contributors should run.

## Testing

Keep the Godot smoke checks deterministic and focused on content loading and core resource invariants. Document any additional test commands in `README.md`.

## Commits and Pull Requests

No Git history is available in this checkout, so there is no established commit convention to follow. Use short, imperative commit subjects that describe one change (for example, `Add input validation`). Pull requests should explain the change and its user impact, list checks run, link related issues when available, and include screenshots for visible UI changes.

## Security and Configuration

Do not commit credentials, tokens, or machine-specific secrets. Provide safe example values in an environment template when configuration is needed, and document required variables without including real secret values.
