# Enemy battle art, batch 01

## Direction correction v2

The active catalog now uses `<unit_id>_idle_6dir_chibi_v2.png` for all four enemies. SE, NW and NE were redrawn with the approved player orientations as pose references; S, SW and N retain the exact v1 runtime pixels. No frame is mirrored. The initial four-view correction drafts were rejected because several directions remained ambiguous.

Each enemy's `battle/source/` directory contains `<unit_id>_nw_corrected_v2.png` (one NW view), `<unit_id>_right_corrected_v2.png` (SE then NE), and `direction_correction_v2_prompts.txt` with the full prompts used by built-in ImageGen. Original v1 sources and sheets remain available. Rebuild with `tools/build_enemy_chibi_sheets.py --v2 <unit_id> ...`.

Visual review uses `docs/art/enemy-battle-art-batch-01-preview-v2.png`, captured from actual BattleUnit instances with Godot's compatibility renderer. Automated checks validate texture loading, capsule replacement, frame selection and all six camera rotations; they do not judge the drawn facing direction. Enemy and player validators reported zero failures after this correction.

The following table records the original v1 production inputs; current runtime paths use the v2 suffix above.

This batch replaces the capsule fallback for four enemies used in the early ash and chain encounters. The high resolution turnarounds are AI-generated provisional sources; each runtime sheet is packed independently so later art can replace one enemy without changing scene code.

| Unit ID | High resolution source | Runtime sheet |
| --- | --- | --- |
| `enemy_goblin_minion` | `assets/units/enemy_goblin_minion/battle/source/enemy_goblin_minion_turnaround_source_v1.png` | `assets/units/enemy_goblin_minion/battle/enemy_goblin_minion_idle_6dir_chibi_v1.png` |
| `enemy_warrior` | `assets/units/enemy_warrior/battle/source/enemy_warrior_turnaround_source_v1.png` | `assets/units/enemy_warrior/battle/enemy_warrior_idle_6dir_chibi_v1.png` |
| `enemy_goblin_shieldbearer` | `assets/units/enemy_goblin_shieldbearer/battle/source/enemy_goblin_shieldbearer_turnaround_source_v1.png` | `assets/units/enemy_goblin_shieldbearer/battle/enemy_goblin_shieldbearer_idle_6dir_chibi_v1.png` |
| `enemy_trap_thrower` | `assets/units/enemy_trap_thrower/battle/source/enemy_trap_thrower_turnaround_source_v1.png` | `assets/units/enemy_trap_thrower/battle/enemy_trap_thrower_idle_6dir_chibi_v1.png` |

Generated with the built-in ImageGen tool. Shared prompt: “Create a new isolated six-direction tactical RPG battle sprite turnaround, using the player warrior battle sheet as a style reference only. Match three-head chibi proportions, a 35–40 degree overhead camera, clustered pixel-like shading, a strong dark outline and restrained earthy fantasy colors. Place six complete full-body idle figures of the same enemy on a transparent 3-column by 2-row canvas. Reading order: SE, S, SW, NW, N, NE. Independently draw SW and NW; maintain outfit, scale and equipment across views. No ground, shadow, labels, grid, scenery or text.”

Character additions to the shared prompt:

- `enemy_goblin_minion`: Small wiry moss-green goblin, large pointed ears, patched brown tunic, crude rusted short sword, frayed red waist tie, alert crouch.
- `enemy_warrior`: Broad human soldier, dark iron kettle helmet, ash-brown gambeson, ochre sash, battered square iron shield and short sword. Distinct from Eir's round shield and teal scarf.
- `enemy_goblin_shieldbearer`: Stocky olive goblin, dark layered leather, oversized scarred rectangular wood shield, blunt iron mace, yellow cloth crest.
- `enemy_trap_thrower`: Lean human with sand-brown hood, weathered dark leather coat, rope coil, hooked iron traps, and a weighted hooked bola.

Pack from project-local sources with `tools/build_enemy_chibi_sheets.py <unit_id> ...`. The catalog owns runtime paths in `resources/visual/units/unit_visual_catalog.csv`; no enemy portrait was added in this batch.
