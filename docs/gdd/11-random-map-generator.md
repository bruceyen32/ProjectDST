# 11. Random Map Generator

This document covers how to use the procedural map generator built into the level editor, and how to manually create new scenes and level data resources from scratch in the Godot editor.

---

## Quick Start — Running the Generator

1. Open the project in Godot and press **F5** (or run `TutorialLevelSelectScene.tscn`).
2. Click **[Dev] Random Map Generator** from the level select menu.
3. The scene opens directly in **Level Editor Mode**. The bottom half of the editor panel is the generator control area.
4. Adjust the parameters (see table below), then click **Generate Random Map**.
5. The map redraws immediately — use the standard tile/spawn brushes to fine-tune if needed.
6. Click **Save Config** to persist the result to `resources/levels/random_map_test_level.tres`.

---

## Generator Parameters

| Control | Range | Description |
|---------|-------|-------------|
| **W** | 5 – 30 | Map width in grid cells |
| **H** | 5 – 30 | Map height in grid cells |
| **MaxElev** | 0 – 3 | Highest elevation band used. `0` = fully flat map |
| **Obstacles** checkbox | on / off | Whether any obstacle tiles are generated |
| **Density%** | 0 – 50 % | Fraction of eligible mid-map cells converted to obstacles |
| **Auto Ramps** checkbox | on / off | Automatically place ramp tiles at height-band edges |
| **Surface Coverage%** | 0 – 100 % | Fraction of passable tiles that receive a surface effect |
| **Allowed Surfaces** | per surface | Multi-select which surface types may appear on the map |

---

## Algorithm Design Rules

The generator follows the same design constraints documented in the Level Designer agent settings:

- **Player zone** (bottom 35 % of rows, high y index) — player spawns placed here.  Flat (height 0) tiles are always eligible.  Elevated plateaus (height > 0) are also eligible if the connected same-height island within the zone is large enough (≥ 3 cells, or ≥ the number of player units, whichever is larger).
- **No hard height-zone caps** — elevation blobs may be centred anywhere on the map, so highlands can appear in the lower half as well as the upper half.
- **High-ground zone** (top 40 %, low y index) — naturally receives more elevation blobs due to blob-centre distribution; enemy spawns placed here.
- **Obstacles** are restricted to the mid-zone (35–65 %) and skip elevated cells.  A BFS connectivity check runs after placement; if the top and bottom halves become disconnected the centre column is cleared automatically.
- **Ramps** — every height-band transition (e.g. height 0→1, 1→2) is guaranteed at least one ramp.  Additional ramps are placed at ~55 % probability for terrain diversity.
- **Surface painting** — applied after ramps, skips obstacle tiles.

---

## How to Create a New Scene and Level Data Manually

### Step 1 — Create level data (`.tres`)

In the **FileSystem** panel:

1. Right-click `res://resources/levels/` → **New Resource…**
2. Search for and select `LevelConfigData` → click **Create**.
3. Name the file (e.g. `my_level.tres`) and save.
4. Select the new `.tres` in the FileSystem; set its properties in the **Inspector**:

| Field | What to set |
|-------|-------------|
| `Map Size` | Width and height in grid cells |
| `Regions` | Click **Add Element** to paint rectangular areas. Set `From Cell`, `To Cell`, `Height`, `Tile Type` |
| `Tiles` | Per-cell overrides. Set `Cell`, `Height`, `Tile Type`, `Surface Id`, `Ramp Uphill Dir` |
| `Player Spawns` | Add entries with `Unit Id` (dropdown) and `Cell` |
| `Enemy Spawns` | Same as player spawns |

### Step 2 — Create a scene script (`.gd`)

Create a new GDScript in `res://scripts/battle/` with these contents:

```gdscript
extends "res://scripts/battle/BaseBattleLevelScene.gd"

func _get_default_level_config() -> LevelConfigData:
    return preload("res://resources/levels/my_level.tres")
```

To open the scene in editor mode by default (generator panel visible), add:

```gdscript
# In the Godot Inspector, set enable_level_edit_mode = true on the root node.
# Or override _ready() to force it:
func _ready() -> void:
    enable_level_edit_mode = true
    super._ready()
```

### Step 3 — Create the scene (`.tscn`)

The fastest method is to duplicate an existing scene:

1. In **FileSystem**, right-click `scenes/battle/HighlandTestScene.tscn` → **Duplicate…**
2. Name it `MyScene.tscn` and save.
3. Open `MyScene.tscn`.
4. Select the root node in the **Scene** panel.
5. In the **Inspector**, click the script field drop-down → **Load** → select your new `.gd` file.
6. To enable Editor Mode by default, tick **Enable Level Edit Mode = true** in the Inspector.
7. Save with **Ctrl + S**.

> **Tip:** Rename the root node to match your scene name.  Double-click it in the Scene panel to rename; Godot updates the `.tscn` automatically.

### Step 4 — Add the scene to the level select menu (optional)

Open [scripts/ui/TutorialLevelSelectScene.gd](../../scripts/ui/TutorialLevelSelectScene.gd) and append an entry to the `TUTORIAL_LEVELS` array:

```gdscript
{
    "title": "My New Level",
    "description": "Short description shown on the card.",
    "scene_path": "res://scenes/battle/MyScene.tscn",
    "enabled": true,
},
```

---

## File Locations Reference

| File | Purpose |
|------|---------|
| `scripts/battle/RandomMapGenerator.gd` | Core procedural algorithm |
| `scripts/battle/BaseBattleLevelScene.gd` | Shared base with editor UI + generator panel |
| `scripts/battle/RandomMapTestScene.gd` | Test scene script (opens in edit mode) |
| `scenes/battle/RandomMapTestScene.tscn` | Playable test scene for the generator |
| `resources/levels/random_map_test_level.tres` | Default level data used by the test scene |
| `scripts/ui/TutorialLevelSelectScene.gd` | Level select menu (add entries here) |

---

## Related Documents

- [10-level-data-editing.md](10-level-data-editing.md) — Full reference for `LevelConfigData` fields and the runtime editor.
- [07-enemy-and-pacing.md](07-enemy-and-pacing.md) — Enemy spawn design guidelines.
