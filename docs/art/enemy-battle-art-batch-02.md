# Enemy battle art, batch 02

Four additional enemies now use six-direction battle sprites instead of capsule fallbacks. This brings the current enemy art coverage to 8 of the 28 enemy rows in `resources/units/unit_data.csv`.

| Unit | Design | Runtime file under `assets/units/<unit_id>/battle/` |
| --- | --- | --- |
| `enemy_boar` | Dark umber quadruped, charcoal bristles, ivory tusks | `enemy_boar_idle_6dir_chibi_v1.png` |
| `enemy_archer_fast` | Uncovered sandy hair, red-brown short jerkin, short bow | `enemy_archer_fast_idle_6dir_chibi_v1.png` |
| `enemy_archer_scout` | Moss-green hood and cape, long bow, back quiver | `enemy_archer_scout_idle_6dir_chibi_v1.png` |
| `enemy_goblin_raider` | Green skin, black mohawk, orange scarf, iron cleaver | `enemy_goblin_raider_idle_6dir_chibi_v1.png` |

Each battle directory contains `source/<unit_id>_turnaround_source_v1.png` and `source/generation_v1_prompt.txt`. Images were created with built-in ImageGen. The exact six-direction pose reference is preserved at `docs/art/enemy-six-direction-pose-reference.png`. It controls camera and facing only; identities and equipment are described independently in each prompt.

The scout's initial NE drawing incorrectly put the bow in her right hand. `source/enemy_archer_scout_ne_corrected_v1.png` replaces that single frame; `source/ne_correction_v1_prompt.txt` records the corrective prompt. Both archers hold bows in the anatomical left hand, while the raider holds its cleaver in the anatomical right hand. No runtime mirroring is used.

Runtime layout is 64 x 384, six 64 x 64 cells ordered SE, S, SW, NW, N, NE, nearest filtering and 0.75 scale. The boar uses visible hoof contacts to estimate the horizontal ground anchor. Direction-specific ground corrections are catalog data. No portraits are included for these ordinary enemies.

Rebuild using `tools/build_enemy_chibi_sheets.py enemy_boar enemy_archer_fast enemy_archer_scout enemy_goblin_raider`. The packer detects independent direction corrections under each source directory. The catalog is `resources/visual/units/unit_visual_catalog.csv`.

Validation: Godot project load passed, enemy visual validator passed for all eight completed enemies, and player visual validator passed. Direction selection is checked at all six camera rotations. `docs/art/enemy-battle-art-batch-02-preview.png` is a compatibility-renderer capture of actual BattleUnit instances, with gold ground-anchor markers. Drawn direction and equipment were reviewed visually as well as checking the data.

Preview command:

```powershell
& 'D:\GodotEngine\Godot_v4.6.1-stable_win64_console.exe' --path . --rendering-method gl_compatibility --log-file .godot\enemy_batch02_validate.log --script res://scripts/battle/tests/ValidateEnemyUnitVisuals.gd -- --save-preview --batch-02
```
