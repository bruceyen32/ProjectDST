---
description: "Use when implementing UI, content data, and localized game text for ProjectDST."
applyTo: "**"
---

- Integrate UI work as editable scene assets so design and art can continue iterating in the engine.

- Route all player-facing text through the existing localization flow and avoid writing Chinese strings directly in code.

- Split gameplay/content configuration by system to avoid edit conflicts. Prefer separate files over one monolithic config.

- Data format decision rules:
	- Static, small, and infrequently changed configuration should use `.tres`.
	- Large datasets that will keep growing should use `.csv`.
	- Dynamic, deeply nested, or external-integration data should use `.json`.

- CSV import configuration:
	- For non-localization CSVs (pure data files), always create a corresponding `.import` file to prevent Godot from auto-treating them as translation files and generating unwanted metadata.
	- The `.import` file must contain **exactly** these three lines with no variations:
		```
		[remap]

		importer="keep"
		```
	- Do NOT write only `importer="keep"` as a single line — Godot requires the `[remap]` section header.
