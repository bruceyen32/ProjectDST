class_name BattleDialogueConditionEvaluator
extends RefCounted

const RelationshipService = preload("res://scripts/dialogue/RelationshipEventService.gd")

static func evaluate(rule: Dictionary, context: Dictionary, fact: Dictionary) -> Dictionary:
	var reasons: Array[String] = []
	if not bool(rule.get("enabled", true)): reasons.append("disabled")
	_match_context_value(rule, context, "node_types", "node_type", reasons)
	_match_context_value(rule, context, "encounter_ids", "encounter_id", reasons)
	_match_context_value(rule, context, "battle_profile_ids", "battle_profile_id", reasons)
	_match_context_value(rule, context, "theme_ids", "theme_id", reasons)
	_match_context_value(rule, context, "difficulty_ids", "difficulty_id", reasons)
	_match_fact_value(rule, fact, "winner", "winner", reasons)
	_match_fact_value(rule, fact, "actor_id", "actor_unit_id", reasons)
	_match_fact_value(rule, fact, "actor_class", "actor_class_id", reasons)
	_match_fact_value(rule, fact, "target_id", "primary_target_unit_id", reasons)
	_match_fact_value(rule, fact, "target_class", "target_class_id", reasons)
	_match_fact_value(rule, fact, "skill_ids", "skill_id", reasons)
	_require_all(rule.get("required_party", []), context.get("party_unit_ids", []), "required_party", reasons)
	_exclude_any(rule.get("excluded_party", []), context.get("party_unit_ids", []), "excluded_party", reasons)
	_require_all(rule.get("required_relics", []), context.get("relic_ids", []), "required_relics", reasons)
	_require_all(rule.get("required_passives", []), context.get("party_passive_ids", []), "required_passives", reasons)
	_require_any_overlap(rule.get("skill_tags", []), fact.get("skill_tags", []), "skill_tags", reasons)
	_require_any_overlap(rule.get("enemy_types", []), context.get("enemy_unit_ids", []), "enemy_types", reasons)
	_require_any_overlap(rule.get("surface_ids", []), fact.get("surface_ids", []), "surface_ids", reasons)
	_require_any_overlap(rule.get("status_ids", []), fact.get("status_ids", []), "status_ids", reasons)
	_check_range(rule, context, "min_act", "max_act", "act_index", reasons)
	_check_range(rule, context, "min_floor", "max_floor", "floor", reasons)
	_check_range(rule, fact, "round_min", "round_max", "round", reasons)
	_check_minimum(rule, fact, "target_count_min", "target_count", reasons)
	if rule.get("hp_below") != null and int(fact.get("hp_percent", 101)) > int(rule.get("hp_below")): reasons.append("hp_percent above hp_below")
	_evaluate_quest(rule, context, reasons)
	_evaluate_relationship(rule, context, reasons)
	return {"eligible": reasons.is_empty(), "failure_reasons": reasons}

static func _evaluate_quest(rule: Dictionary, context: Dictionary, reasons: Array[String]) -> void:
	var quest_ids: Array = rule.get("required_quest_ids", [])
	var required_states: Array = rule.get("required_quest_states", [])
	var required_stages: Array = rule.get("required_quest_stages", [])
	var required_flags: Array = rule.get("required_quest_flags", [])
	var excluded_flags: Array = rule.get("excluded_quest_flags", [])
	if quest_ids.is_empty() and required_states.is_empty() and required_stages.is_empty() and required_flags.is_empty() and excluded_flags.is_empty(): return
	var quest_states: Dictionary = context.get("quest_states", {})
	if quest_ids.is_empty(): reasons.append("required_quest_ids missing"); return
	for raw_id in quest_ids:
		var quest_id := String(raw_id)
		if not quest_states.has(quest_id): reasons.append("quest '%s' missing" % quest_id); continue
		var state: Dictionary = quest_states[quest_id]
		if not required_states.is_empty() and not required_states.has(String(state.get("state", "")).to_lower()): reasons.append("quest '%s' state mismatch" % quest_id)
		if not required_stages.is_empty() and not required_stages.has(String(state.get("stage", "")).to_lower()): reasons.append("quest '%s' stage mismatch" % quest_id)
		var flags: Array = state.get("flags", [])
		_require_all(required_flags, flags, "quest '%s' flags" % quest_id, reasons)
		_exclude_any(excluded_flags, flags, "quest '%s' excluded flags" % quest_id, reasons)

static func _evaluate_relationship(rule: Dictionary, context: Dictionary, reasons: Array[String]) -> void:
	var pair_text := String(rule.get("relationship_pair", "")).strip_edges().to_lower()
	var event_ids: Array = rule.get("relationship_event_ids", [])
	var has_bounds := false
	for field in ["min_affinity", "max_affinity", "min_respect", "max_respect", "min_tension", "max_tension", "min_debt", "max_debt"]:
		if rule.get(field) != null: has_bounds = true
	if pair_text.is_empty() and not has_bounds and event_ids.is_empty(): return
	var parts := pair_text.split("|", false)
	if parts.size() != 2: reasons.append("relationship_pair invalid"); return
	var pair_key := RelationshipService.canonical_pair(parts[0], parts[1])
	var store: Dictionary = context.get("relationship_state", {})
	if not store.has(pair_key): reasons.append("relationship pair '%s' missing" % pair_key); return
	var pair: Dictionary = store[pair_key]
	for stat in ["affinity", "respect", "tension", "debt"]:
		var value := int(pair.get(stat, 0))
		var minimum: Variant = rule.get("min_%s" % stat)
		var maximum: Variant = rule.get("max_%s" % stat)
		if minimum != null and value < int(minimum): reasons.append("%s below minimum" % stat)
		if maximum != null and value > int(maximum): reasons.append("%s above maximum" % stat)
	if not event_ids.is_empty():
		var recent := RelationshipService.recent_event_ids(pair, int(context.get("relationship_battle_serial", 0)))
		_require_any_overlap(event_ids, recent, "relationship_event_ids", reasons)

static func _match_context_value(rule: Dictionary, context: Dictionary, rule_field: String, context_field: String, reasons: Array[String]) -> void:
	var allowed: Array = rule.get(rule_field, [])
	if not allowed.is_empty() and not allowed.has(String(context.get(context_field, "")).to_lower()): reasons.append("%s mismatch" % context_field)

static func _match_fact_value(rule: Dictionary, fact: Dictionary, rule_field: String, fact_field: String, reasons: Array[String]) -> void:
	var allowed: Array = rule.get(rule_field, [])
	if not allowed.is_empty() and not allowed.has(String(fact.get(fact_field, "")).to_lower()): reasons.append("%s mismatch" % fact_field)

static func _require_all(required: Variant, actual: Variant, label: String, reasons: Array[String]) -> void:
	var required_values: Array = required if typeof(required) == TYPE_ARRAY else []
	var actual_values: Array = actual if typeof(actual) == TYPE_ARRAY else []
	for value in required_values:
		if not actual_values.has(value): reasons.append("%s requires %s" % [label, value])

static func _exclude_any(excluded: Variant, actual: Variant, label: String, reasons: Array[String]) -> void:
	var excluded_values: Array = excluded if typeof(excluded) == TYPE_ARRAY else []
	var actual_values: Array = actual if typeof(actual) == TYPE_ARRAY else []
	for value in excluded_values:
		if actual_values.has(value): reasons.append("%s excludes %s" % [label, value])

static func _require_any_overlap(required: Variant, actual: Variant, label: String, reasons: Array[String]) -> void:
	var required_values: Array = required if typeof(required) == TYPE_ARRAY else []
	if required_values.is_empty(): return
	var actual_values: Array = actual if typeof(actual) == TYPE_ARRAY else []
	for value in required_values:
		if actual_values.has(value): return
	reasons.append("%s mismatch" % label)

static func _check_range(rule: Dictionary, source: Dictionary, min_field: String, max_field: String, value_field: String, reasons: Array[String]) -> void:
	var value := int(source.get(value_field, 0))
	if rule.get(min_field) != null and value < int(rule.get(min_field)): reasons.append("%s below minimum" % value_field)
	if rule.get(max_field) != null and value > int(rule.get(max_field)): reasons.append("%s above maximum" % value_field)

static func _check_minimum(rule: Dictionary, source: Dictionary, min_field: String, value_field: String, reasons: Array[String]) -> void:
	if rule.get(min_field) != null and int(source.get(value_field, 0)) < int(rule.get(min_field)): reasons.append("%s below minimum" % value_field)
