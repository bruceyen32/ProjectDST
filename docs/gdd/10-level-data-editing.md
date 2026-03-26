# 10. Level Data Editing Workflow

This document explains how planners can edit map data and spawn points without changing code.

## Data File

Each level uses a `LevelConfigData` resource in `resources/levels/`.

Main fields:
- `map_size`: map width and height in grid cells.
- `regions`: rectangle brush entries for bulk painting.
- `tiles`: single-cell overrides for precise edits.
- `player_spawns`: player unit spawn list.
- `enemy_spawns`: enemy unit spawn list.

Tile controls:
- `tile_type`: `normal` / `obstacle` / `ramp`
- `height`: cell height (0 to 3)
- `surface_id`: surface key (`none`, `mud`, `fire`, etc.)
- `ramp_uphill_dir`: ramp direction (`(1,0)`, `(-1,0)`, `(0,1)`, `(0,-1)`)

Spawn controls:
- `unit_id`: selectable from unit data IDs
- `cell`: spawn cell position

## Runtime Editor Mode

All battle test scenes now inherit a shared template and support live editing mode.

Enable on scene root:
- `enable_level_edit_mode = true`

Panel actions:
- Left click: paint tile or place/update spawn
- Right click: erase tile override or remove spawn at cell
- `Save Config`: writes current resource to disk
- `Reload Config`: reloads resource from disk

Modes:
- `tile`
- `player_spawn`
- `enemy_spawn`

## Scene Template

All of the following now use the same base script:
- `scripts/battle/BattleScene.gd`
- `scripts/battle/ElementalSurfaceTestScene.gd`
- `scripts/battle/HighlandTestScene.gd`
- `scripts/battle/LargeMapTestScene.gd`

Shared base:
- `scripts/battle/BaseBattleLevelScene.gd`

This keeps level import, spawn loading, and edit-mode behavior consistent across scenes.
