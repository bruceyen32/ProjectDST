# ProjectDST Copilot Instructions

## Project Identity
- ProjectDST is a Godot 4 tactical hex-grid combat roguelite project. The battle map uses isometric hex tiles with axial coordinates (`Vector2i(q, r)`).
- Core development priorities are maintainability, data-driven tuning, and designer-friendly iteration.

## Architecture Expectations
- Keep battle flow orchestration in BattleManager; do not re-bloat it with domain logic.
- Prefer existing delegated systems before adding new code paths:
  - Status lifecycle in StatusSystem
  - Damage/counter/guard/knockback resolution in CombatResolver
  - Target filtering/range/LoS in TargetingSystem
  - Surface interactions in SurfaceSystem
  - Class-specific execution in scripts/battle/skills/*SkillLogic.gd via SkillExecutor
- Reuse EventBus for cross-system events when direct coupling is avoidable.

## Data-Driven Rules
- Keep numeric tuning centralized in CSV and avoid scattering magic numbers in logic.
- Skill implementation follows CSV + .tres dual-layer flow:
  1. Add skill row in resources/units/skills/skill_data.csv
  2. Create matching skill_*.tres in resources/units/skills/
  3. Register SKILL_PATHS mapping in scripts/units/SkillDataCsvLoader.gd
  4. Add localization keys in resources/text/game_strings.csv
  5. Implement behavior in class logic module under scripts/battle/skills/
- Use format by data shape:
  - .tres for small static config
  - .csv for large/growing tabular data
  - .json for nested/dynamic integration data

## Localization and UI
- Route all player-facing text through localization utilities (GameText and CSV text keys).
- Do not hardcode Chinese player-facing strings in scripts.
- Implement UI work as editable scene assets (.tscn) so design/art can continue iteration in engine.

## GDScript Safety
- In static helper logic with untyped manager-like parameters, avoid inferred := for method returns.
- Use explicit typing for values from untyped calls, e.g. var value: int = manager.some_method(...).
- Preserve current naming and style conventions used by neighboring files.

## Change Workflow
- Prefer small, system-scoped changes over cross-system rewrites.
- When touching non-localization CSV files, ensure paired .import uses importer="keep".
- Validate behavior with targeted tests/scenes when changing battle, roguelite, or level-related data.

## Bug Learning Workflow
- When the user reports a bug with logs, fix the issue and also record a short reusable bug note.
- Store bug notes in repository memory so future tasks can reuse lessons and avoid repeating mistakes.
- Each note should include: symptom, root cause, fix summary, and a prevention rule/checklist item.
- If an existing note matches the same pattern, update it instead of creating duplicate notes.