# Repository Guidelines

## Project Structure

Godot project files live at the root. GDScript modules are under `src/`, content resources under `content/`, the main scene under `scenes/`, and smoke tests under `tests/`. Keep `.godot/` generated state and local-only configuration out of source control.

## Build, Test, and Development

Use Godot 4.8. Run the game with `godot --path .`. Run the resource smoke test with `godot --headless --path . --script res://tests/content_catalog_smoke.gd`, then verify the scene starts with `godot --headless --path . --quit-after 5`. There is no separate formatter or linter configured. Do not claim a check passed unless you ran it.

## Coding Style and Naming

Follow the conventions of the language and formatter selected by the project. Keep modules focused, use descriptive names, and match the existing naming style. Prefer automated formatting and linting over manual style rules. Add or update configuration with the first implementation that needs it, and document the commands contributors should run.

## Testing

Keep the Godot smoke checks deterministic and focused on content loading and core resource invariants. Document any additional test commands in `README.md`.

## Commits and Pull Requests

No Git history is available in this checkout, so there is no established commit convention to follow. Use short, imperative commit subjects that describe one change (for example, `Add input validation`). Pull requests should explain the change and its user impact, list checks run, link related issues when available, and include screenshots for visible UI changes.

## Security and Configuration

Do not commit credentials, tokens, or machine-specific secrets. Provide safe example values in an environment template when configuration is needed, and document required variables without including real secret values.
