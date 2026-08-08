class_name EnemyActionPlanner
extends RefCounted

static func choose_best(_context: EnemyAIContext, actions: Array[EnemyActionPlan]) -> EnemyActionPlan:
	if actions.is_empty():
		return null
	actions.sort_custom(func(a, b):
		if not is_equal_approx(a.utility_score, b.utility_score):
			return a.utility_score > b.utility_score
		if a.estimated_ap_cost != b.estimated_ap_cost:
			return a.estimated_ap_cost < b.estimated_ap_cost
		return a.action_type < b.action_type
	)
	return actions[0]
