class_name MetricWeightModifier
extends EnemyBehaviorModifier

## 通用特化：把 action.metrics 中某個戰術指標乘上權重並加入分數。

@export_enum("hazard_push", "retreat_value", "target_mobility", "protection_value", "ap_preservation", "surface_combo") var metric_key: String = "hazard_push"
@export_range(-20.0, 20.0, 0.05, "or_less", "or_greater") var metric_weight: float = 1.0

func adjust_score(_context: EnemyAIContext, action: EnemyActionPlan, base_score: float) -> float:
	if not enabled or metric_key.is_empty():
		return base_score
	return base_score + float(action.metrics.get(metric_key, 0.0)) * metric_weight
