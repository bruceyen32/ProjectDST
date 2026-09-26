class_name BattleDialogueDataLoader
extends RefCounted

const RULES_PATH := "res://resources/dialogue/battle_dialogue_rules.csv"
const LINES_PATH := "res://resources/dialogue/battle_dialogue_lines.csv"
const PHASES := ["pre_battle", "reactive", "post_battle"]
const ONCE_SCOPES := ["none", "battle", "act", "run", "profile"]
const SOURCE_LAYERS := ["encounter", "relationship", "quest"]
const PORTRAIT_SLOTS := ["", "auto", "left", "center", "right", "none"]
const PORTRAIT_ACTIONS := ["", "show", "replace", "hide", "keep", "clear"]
var rules_by_id: Dictionary = {}
var lines_by_id: Dictionary = {}
var index: Dictionary = {}
var errors: Array[String] = []

func load_catalog() -> bool:
	rules_by_id.clear(); lines_by_id.clear(); index.clear(); errors.clear()
	_load_rules(); _load_lines()
	for dialogue_id in rules_by_id:
		if not lines_by_id.has(dialogue_id): errors.append("Rule '%s' has no dialogue lines." % dialogue_id)
	for dialogue_id in lines_by_id:
		if not rules_by_id.has(dialogue_id): errors.append("Lines reference unknown dialogue '%s'." % dialogue_id)
		var expected := 0
		for line in lines_by_id[dialogue_id]:
			if int((line as Dictionary).get("line_index", -1)) != expected: errors.append("Lines '%s': line_index must start at 0 and be contiguous." % dialogue_id)
			expected += 1
	for dialogue_id in rules_by_id:
		var rule: Dictionary = rules_by_id[dialogue_id]
		var key := "%s:%s" % [rule.phase, rule.trigger]
		if not index.has(key): index[key] = []
		(index[key] as Array).append(rule)
	return errors.is_empty()

func candidates(phase: String, trigger: String) -> Array:
	return (index.get("%s:%s" % [phase, trigger], []) as Array).duplicate()

func _load_rules() -> void:
	for row in _read_csv(RULES_PATH):
		var dialogue_id := String(row.get("dialogue_id", "")).strip_edges().to_lower()
		var phase := String(row.get("phase", "")).strip_edges().to_lower()
		var scope := String(row.get("once_scope", "none")).strip_edges().to_lower()
		var source_layer := String(row.get("source_layer", "encounter")).strip_edges().to_lower()
		if dialogue_id.is_empty() or rules_by_id.has(dialogue_id) or not phase in PHASES or not scope in ONCE_SCOPES or not source_layer in SOURCE_LAYERS:
			errors.append("Invalid rule row '%s'." % dialogue_id); continue
		row["dialogue_id"] = dialogue_id; row["phase"] = phase; row["trigger"] = String(row.get("trigger", "")).strip_edges().to_lower(); row["once_scope"] = scope; row["source_layer"] = source_layer
		row["exclusivity_group"] = String(row.get("exclusivity_group", "")).strip_edges().to_lower()
		row["enabled"] = String(row.get("enabled", "true")).to_lower() != "false"
		row["priority"] = int(String(row.get("priority", "0"))); row["weight"] = maxf(0.0, float(String(row.get("weight", "1")))); row["max_per_battle"] = int(String(row.get("max_per_battle", "0")))
		for field in ["node_types", "encounter_ids", "battle_profile_ids", "theme_ids", "difficulty_ids", "winner", "required_party", "excluded_party", "required_relics", "required_passives", "actor_id", "actor_class", "target_id", "target_class", "skill_ids", "skill_tags", "enemy_types", "surface_ids", "status_ids", "required_quest_ids", "required_quest_states", "required_quest_stages", "required_quest_flags", "excluded_quest_flags", "relationship_event_ids"]: row[field] = _split_values(String(row.get(field, "")))
		row["relationship_pair"] = String(row.get("relationship_pair", "")).strip_edges().to_lower()
		for field in ["min_act", "max_act", "min_floor", "max_floor", "hp_below", "target_count_min", "round_min", "round_max", "min_affinity", "max_affinity", "min_respect", "max_respect", "min_tension", "max_tension", "min_debt", "max_debt"]:
			row[field] = _optional_int(String(row.get(field, "")))
		if source_layer == "relationship":
			var pair_parts := String(row.get("relationship_pair", "")).split("|", false)
			if pair_parts.size() != 2 or String(pair_parts[0]).strip_edges() == String(pair_parts[1]).strip_edges():
				errors.append("Relationship rule '%s' requires relationship_pair 'unit_a|unit_b'." % dialogue_id); continue
			pair_parts.sort()
			row["relationship_pair"] = "%s|%s" % [String(pair_parts[0]).strip_edges(), String(pair_parts[1]).strip_edges()]
		if source_layer == "quest" and (row.get("required_quest_ids", []) as Array).is_empty():
			errors.append("Quest rule '%s' requires at least one required_quest_id." % dialogue_id); continue
		rules_by_id[dialogue_id] = row

func _load_lines() -> void:
	for row in _read_csv(LINES_PATH):
		var dialogue_id := String(row.get("dialogue_id", "")).strip_edges().to_lower()
		if dialogue_id.is_empty() or String(row.get("text_key", "")).strip_edges().is_empty(): errors.append("Invalid line row '%s'." % dialogue_id); continue
		row["line_index"] = int(String(row.get("line_index", "-1")))
		row["emotion"] = String(row.get("emotion", "neutral")).strip_edges().to_lower()
		row["portrait_slot"] = String(row.get("portrait_slot", "")).strip_edges().to_lower()
		row["portrait_action"] = String(row.get("portrait_action", "")).strip_edges().to_lower()
		if not row["portrait_slot"] in PORTRAIT_SLOTS:
			errors.append("Line '%s:%s' has invalid portrait_slot." % [dialogue_id, row["line_index"]]); continue
		if not row["portrait_action"] in PORTRAIT_ACTIONS:
			errors.append("Line '%s:%s' has invalid portrait_action." % [dialogue_id, row["line_index"]]); continue
		if not lines_by_id.has(dialogue_id): lines_by_id[dialogue_id] = []
		(lines_by_id[dialogue_id] as Array).append(row)
	for dialogue_id in lines_by_id: (lines_by_id[dialogue_id] as Array).sort_custom(func(a, b): return int(a.line_index) < int(b.line_index))

func _read_csv(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: errors.append("Cannot open %s." % path); return []
	var headers := file.get_csv_line(); var rows: Array = []
	while not file.eof_reached():
		var values := file.get_csv_line()
		if values.is_empty() or (values.size() == 1 and String(values[0]).strip_edges().is_empty()): continue
		var row := {}
		for i in headers.size(): row[String(headers[i])] = String(values[i]).strip_edges() if i < values.size() else ""
		rows.append(row)
	return rows

func _split_values(value: String) -> Array[String]:
	var result: Array[String] = []
	for part in value.split("|", false):
		var normalized := part.strip_edges().to_lower()
		if not normalized.is_empty(): result.append(normalized)
	return result

func _optional_int(value: String) -> Variant:
	var normalized := value.strip_edges()
	return null if normalized.is_empty() else int(normalized)
