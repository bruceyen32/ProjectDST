# 16. Roguelite Tower Theme Implementation Plan

This chapter defines the migration plan from the former fixed 10-floor node map to a 16-layer, theme-arc based dynamic tower run: 15 mixed pre-boss nodes followed by one final Boss.

## 16.1 Current State Confirmation

Current implementation facts:
- Tower nodes are read by `RogueliteRun` from `resources/roguelite/roguelite_nodes.json`.
- Node progression is floor-locked by `_rebuild_accessible_nodes()` and only unlocks the next floor.
- Battles use `battle_profile_id` resolved from `resources/roguelite/roguelite_battle_profiles.csv`.
- Battle map pressure is tuned by `resources/roguelite/roguelite_battle_difficulty.tres` with floor range matching.

Current pain points:
- The run graph is static and repeats quickly across runs.
- Theme composition is not modeled as first-class data.
- Boss identity and class-soul reward are not represented as reusable content blocks.

## 16.2 New Data Structure (V2)

### A. Generation Rules JSON (dynamic and nested)
- File: `resources/roguelite/roguelite_tower_generation.json`
- Purpose: controls run length and segment sizing.
- Rule: use JSON because generation policy is dynamic and nested.

Current fields:
- `segment_count`
- `segment_size_min`
- `segment_size_max`
- `total_nodes_min`
- `total_nodes_max`

### B. Theme Arc CSV (growing content list)
- File: `resources/roguelite/roguelite_theme_arcs.csv`
- Import config: keep importer (`.import` created).
- Purpose: each row defines one tower theme arc and its boss soul binding.

Current fields:
- `id`
- `title_key`
- `desc_key`
- `boss_profile_id`
- `boss_title_key`
- `boss_desc_key`
- `soul_job_id`

### C. Theme Encounter CSV (growing matchup pool)
- File: `resources/roguelite/roguelite_theme_encounters.csv`
- Import config: keep importer (`.import` created).
- Purpose: maps each theme to encounter profile pools by node role.

Current fields:
- `theme_id`
- `node_role` (`battle` / `elite` / `boss`)
- `battle_profile_ids` (pipe-separated)

### D. Battle Profiles CSV expansion
- File: `resources/roguelite/roguelite_battle_profiles.csv`
- Purpose: provide enough enemy combinations for theme variance and soul bosses.

## 16.3 Runtime Architecture

`RogueliteRun` now supports:
- Building run-time node list at run start (`_build_run_nodes()`).
- Storing generated nodes in run state (`run_nodes`) instead of relying only on static source.
- Falling back to static `roguelite_nodes.json` when new data is missing.
- Optional mission-forced themes through EventBus hook:
  - `get_roguelite_required_theme_ids()` if provided.

Progression logic remains compatible:
- Existing floor unlock and node accessibility checks are unchanged.
- Existing UI card/edge rendering still works because node shape (`id/type/floor/x/y/prev/next`) is preserved.

## 16.4 Implementation Sequence

### Step 1 (done)
- Introduce V2 tower content sources into `roguelite_mode.json`.
- Add generation JSON + theme CSV files.
- Extend `RogueliteRun` loaders and dynamic node generation.
- Keep fallback compatibility with legacy static nodes.

### Step 2
- Add localization entries for theme and boss keys used in V2 rows.
- Add battle note localization keys for new battle profiles.

### Step 3
- Implement class-soul boss reward application in post-boss flow:
  - consume `rewards.job_soul_id`
  - open one-time class-change choice UI
  - persist result to party unit states.

### Step 4
- Add anti-repeat run constraints:
  - prevent high overlap with previous run's theme sequence
  - avoid same first arc in consecutive runs
  - cap duplicate enemy pair frequency.

### Step 5
- Integrate quest guarantee policy:
  - read active quest theme requirements
  - force at least one matching arc in run generation
  - resolve multi-quest conflicts by priority policy.

### Step 6
- Balance pass and QA telemetry:
  - 10-run repetition rate
  - casualty trend by floor and theme
  - same-build adaptation pressure checks.

## 16.5 Acceptance Checklist

- Every run has 10 combat nodes; shop, event and rest nodes are inserted between them as route choices rather than counted as combat length.
- Theme arcs must be short enough that a normal battle can be completed and rewarded quickly; a full run remains within the 20-40 minute pacing target.
- At least one boss can be a class-soul boss profile.
- Node graph remains playable in tower UI without manual fixes.
- Missing V2 files does not break run start (fallback works).
