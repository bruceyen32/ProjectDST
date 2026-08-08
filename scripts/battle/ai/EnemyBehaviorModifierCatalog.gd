class_name EnemyBehaviorModifierCatalog
extends RefCounted

static func create_many(ids: Array[String]) -> Array[EnemyBehaviorModifier]:
	var result: Array[EnemyBehaviorModifier] = []
	for id in ids:
		var modifier := create_modifier(id)
		if modifier != null:
			result.append(modifier)
	return result

static func create_modifier(raw_id: String) -> EnemyBehaviorModifier:
	var id := raw_id.strip_edges().to_lower()
	var modifier := MetricWeightModifier.new()
	modifier.modifier_id = id
	match id:
		"prefer_cliff_execution":
			modifier.metric_key = "hazard_push"
			modifier.metric_weight = 4.0
		"retreat_from_melee":
			modifier.metric_key = "retreat_value"
			modifier.metric_weight = 1.5
		"focus_high_mobility":
			modifier.metric_key = "target_mobility"
			modifier.metric_weight = 0.35
		"protect_ally":
			modifier.metric_key = "protection_value"
			modifier.metric_weight = 1.5
		"reserve_ap_for_skill":
			modifier.metric_key = "ap_preservation"
			modifier.metric_weight = 0.8
		"prefer_surface_combo":
			modifier.metric_key = "surface_combo"
			modifier.metric_weight = 2.0
		_:
			return null
	return modifier
