# Battle Skill Refactor Plan

## Goal
Reduce the responsibility of `scripts/battle/BattleManager.gd` so it mainly coordinates battle flow, while skill-specific behavior lives in dedicated modules.

## Current Problems
- `BattleManager.gd` mixes turn flow, input handling, targeting, combat resolution, status ticking, and job skill rules.
- Warrior and mage skill implementations are interleaved with generic combat execution.
- Skill-specific temporary state (for example delayed detonation markers) is hard to find and easy to break during unrelated edits.

## Stage Plan

### Stage 1: Extract skill execution modules
Status: completed

Target result:
- Add `scripts/battle/skills/SkillExecutor.gd`
- Add `scripts/battle/skills/WarriorSkillLogic.gd`
- Add `scripts/battle/skills/MageSkillLogic.gd`
- `BattleManager.gd` delegates skill execution, post-hit skill logic, special target filters, special LoS overrides, and skill-owned round state updates.

Moved responsibilities in this stage:
- Warrior active skill execution
- Warrior on-hit status logic
- Mage active skill execution
- Mage delayed detonation lifecycle
- Mage special hit bonuses / armor break application
- Skill-specific target filtering
- Skill-specific line-of-sight overrides

### Stage 2: Extract status system
Status: completed

Target result:
- Add a dedicated `StatusSystem` module for apply/tick/clear/query operations.
- Replace per-status direct manipulation in `BattleManager.gd` with system calls.

Candidate responsibilities to move:
- Status maps
- `apply/get/tick` helpers
- turn-start status processing
- per-unit and full cleanup

Completed in this stage:
- Added `scripts/battle/StatusSystem.gd`
- Moved status apply/get/tick helpers into `StatusSystem`
- Moved turn-start status processing into `StatusSystem`
- Moved per-unit and full cleanup into `StatusSystem`
- Moved damage-transfer guardian lookup into `StatusSystem`
- Added `scripts/battle/BattleStatusState.gd` to own status dictionaries
- Routed remaining common counter/reactive-bonus dictionary mutations through `StatusSystem` helpers

Remaining in this stage:
- None

### Stage 3: Extract combat resolver
Status: completed

Target result:
- Add a `CombatResolver` responsible for damage, defense modifiers, counter, guard, transfer, knockback-adjacent combat modifiers.

Candidate responsibilities to move:
- `_apply_combat_damage`
- `_try_trigger_counter`
- armor-break damage amplification
- guard / transfer modifiers

Completed in this stage:
- Added `scripts/battle/CombatResolver.gd`
- Moved `_apply_combat_damage` core logic into `CombatResolver`
- Moved `_try_trigger_counter` logic into `CombatResolver`
- Moved seismic-guard burst per-target hit resolution into `CombatResolver`
- Migrated battle/skill call sites to call `CombatResolver` directly
- Removed redundant combat-damage/counter wrappers from `BattleManager.gd`

Remaining in this stage:
- None (new non-standard damage branches should default to `CombatResolver`)

### Stage 4: Extract targeting system
Status: completed

Target result:
- Add a `TargetingSystem` for targetable cells, affected cells, and LoS logic.

Candidate responsibilities to move:
- skill target selection rules
- special target filters
- line / aoe / sweep target cell calculations
- special LoS rules

Completed in this stage:
- Added `scripts/battle/TargetingSystem.gd`
- Moved `_get_skill_targetable_cells` logic into `TargetingSystem`
- Moved `_has_skill_target_line_of_sight` logic into `TargetingSystem`
- Moved `_get_skill_affected_cells` logic into `TargetingSystem`
- Moved line and front-sweep geometry implementations into `TargetingSystem`
- Switched battle and mage call sites to use `TargetingSystem` directly
- Removed redundant targeting wrappers from `BattleManager.gd`

Remaining in this stage:
- None

## Refactor Rules
- Keep battle flow in `BattleManager.gd`.
- Keep skill tuning in CSV-based loaders rather than embedding numbers in `.gd` files.
- Prefer low-risk delegation first; avoid changing battle results and architecture in the same patch unless necessary.
- When moving logic, preserve public behavior first and simplify dependencies later.

## Practical Order For Upcoming Work
1. Finish Stage 1 delegation for warrior and mage.
2. Verify battle still runs with static checks after every extraction step.
3. Start Stage 2 only after Stage 1 function boundaries are stable.
4. Move one responsibility group at a time; avoid mixing status-system and combat-resolver changes in the same patch.

## Notes
- `Delayed Detonation` is the main mage-owned round state currently living in `BattleManager.gd`.
- Warrior and mage skills should continue using `resources/config/battle_skill_tuning.csv` for tuneable runtime parameters.
