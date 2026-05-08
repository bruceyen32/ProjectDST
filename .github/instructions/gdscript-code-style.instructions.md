---
description: "Use when editing GDScript code in ProjectDST to enforce safe typing, module boundaries, and localization-safe patterns."
applyTo: "**/*.gd"
---

- Prefer explicit typing when return type inference may be ambiguous.
  - Especially when reading values through untyped manager/context parameters in static helpers, use `var x: Type = ...` instead of `var x := ...`.

- Keep battle logic modular and avoid dumping domain behavior back into orchestrators.
  - Turn flow belongs in BattleManager.
  - Status behavior belongs in StatusSystem.
  - Damage/counter/guard/knockback behavior belongs in CombatResolver.
  - Target filtering and LoS belong in TargetingSystem.
  - Surface interaction behavior belongs in SurfaceSystem.

- Keep tuning values data-driven.
  - Prefer reading configured values from CSV/.tres loaders rather than introducing new hardcoded constants.

- Route player-facing text through localization.
  - Avoid hardcoding Chinese display strings in scripts.
  - Use localization keys and GameText access patterns.

- Maintain local style consistency.
  - Match naming, exported fields, preload placement, and commenting style used in nearby files.
  - Prefer narrow, system-focused changes over broad rewrites.
