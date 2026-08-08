class_name BossBehaviorModule
extends Resource

## Boss 專屬模式的程式擴充點。具體 Boss 可繼承此類別，加入候選或調整評分。
## 模組不得直接扣 AP 或改戰場；最後執行仍由 BattleActionService 驗證。

@export var module_id: String = ""

func is_active(_context: EnemyAIContext, phase: BossPhaseProfile) -> bool:
	return phase != null and (phase.behavior_module_ids.is_empty() or phase.behavior_module_ids.has(module_id))

func generate_actions(_context: EnemyAIContext, _phase: BossPhaseProfile) -> Array[EnemyActionPlan]:
	return []

func adjust_score(_context: EnemyAIContext, _phase: BossPhaseProfile, _action: EnemyActionPlan, base_score: float) -> float:
	return base_score

func on_phase_enter(_manager, _unit, _phase: BossPhaseProfile) -> void:
	pass
