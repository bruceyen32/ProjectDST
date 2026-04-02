extends RefCounted
class_name WorldEventEngine

static func load_event_db(path: String) -> Dictionary:
	var result := {
		"ok": false,
		"events": {},
		"errors": PackedStringArray(),
		"warnings": PackedStringArray(),
	}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result["errors"].append("WorldEventEngine: failed to open event file: %s" % path)
		return result

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		result["errors"].append("WorldEventEngine: event file root must be object: %s" % path)
		return result

	var root: Dictionary = parsed
	var events_arr: Array = root.get("events", [])
	if events_arr.is_empty():
		result["errors"].append("WorldEventEngine: no events found in %s" % path)
		return result

	var by_id: Dictionary = {}
	for i in range(events_arr.size()):
		var raw: Variant = events_arr[i]
		if typeof(raw) != TYPE_DICTIONARY:
			result["warnings"].append("WorldEventEngine: events[%d] is not object; skipped" % i)
			continue
		var event: Dictionary = raw
		var event_id := String(event.get("id", "")).strip_edges()
		if event_id.is_empty():
			result["warnings"].append("WorldEventEngine: events[%d] missing id; skipped" % i)
			continue
		if by_id.has(event_id):
			result["warnings"].append("WorldEventEngine: duplicate event id '%s'; last one wins" % event_id)
		by_id[event_id] = _normalize_event(event, event_id)

	if by_id.is_empty():
		result["errors"].append("WorldEventEngine: all events invalid in %s" % path)
		return result

	result["ok"] = true
	result["events"] = by_id
	return result

static func resolve_event(event_ref: Dictionary, event_db: Dictionary, warnings: PackedStringArray, context: String) -> Dictionary:
	var event_id := String(event_ref.get("event_id", "")).strip_edges()
	if event_id.is_empty():
		return _normalize_event(event_ref, String(event_ref.get("id", "%s_inline" % context)))

	if not event_db.has(event_id):
		warnings.append("WorldEventEngine: missing event_id '%s' (%s)" % [event_id, context])
		return _normalize_event(event_ref, event_id)

	var base_event: Dictionary = event_db[event_id]
	var normalized_ref := _normalize_event(event_ref, event_id)
	var explicit_override_keys := PackedStringArray()
	var raw_override_keys: Variant = event_ref.get("override_keys", PackedStringArray())
	if typeof(raw_override_keys) == TYPE_ARRAY:
		var raw_arr: Array = raw_override_keys
		for key_raw in raw_arr:
			var key_name := String(key_raw).strip_edges()
			if not key_name.is_empty():
				explicit_override_keys.append(key_name)
	if explicit_override_keys.is_empty():
		for key_raw in event_ref.keys():
			var key_name := String(key_raw).strip_edges()
			if not key_name.is_empty():
				explicit_override_keys.append(key_name)
	normalized_ref["override_keys"] = explicit_override_keys
	var merged := _merge_event_with_keys(base_event, normalized_ref)
	merged["event_id"] = event_id
	if String(merged.get("id", "")).is_empty():
		merged["id"] = event_id
	return merged

static func check_conditions(event: Dictionary, state: Dictionary) -> bool:
	var conditions: Variant = event.get("conditions", {})
	if typeof(conditions) != TYPE_DICTIONARY:
		return true
	var cond: Dictionary = conditions

	var tags: Dictionary = state.get("tags", {})
	var supplies := int(state.get("supplies", 0))
	var elapsed_time := int(state.get("elapsed_time", 0))
	var quest_states: Dictionary = state.get("quest_states", {})

	var required_tags: Variant = cond.get("required_tags_all", [])
	if typeof(required_tags) == TYPE_ARRAY:
		for t in required_tags:
			if not tags.has(String(t)):
				return false

	var forbidden_tags: Variant = cond.get("forbidden_tags_any", [])
	if typeof(forbidden_tags) == TYPE_ARRAY:
		for t in forbidden_tags:
			if tags.has(String(t)):
				return false

	if cond.has("min_supplies") and supplies < int(cond["min_supplies"]):
		return false
	if cond.has("max_supplies") and supplies > int(cond["max_supplies"]):
		return false
	if cond.has("min_time") and elapsed_time < int(cond["min_time"]):
		return false
	if cond.has("max_time") and elapsed_time > int(cond["max_time"]):
		return false

	var required_quest_states: Variant = cond.get("required_quest_states", [])
	if typeof(required_quest_states) == TYPE_ARRAY:
		for row_raw in required_quest_states:
			if typeof(row_raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = row_raw
			var quest_id := String(row.get("quest_id", "")).strip_edges()
			var expected_state := String(row.get("state", "")).strip_edges()
			if quest_id.is_empty() or expected_state.is_empty():
				continue
			if not quest_states.has(quest_id):
				return false
			var qrow: Dictionary = quest_states[quest_id]
			if String(qrow.get("state", "")) != expected_state:
				return false

	var required_quest_stages: Variant = cond.get("required_quest_stages", [])
	if typeof(required_quest_stages) == TYPE_ARRAY:
		for row_raw in required_quest_stages:
			if typeof(row_raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = row_raw
			var quest_id := String(row.get("quest_id", "")).strip_edges()
			var expected_stage := String(row.get("stage", "")).strip_edges()
			if quest_id.is_empty() or expected_stage.is_empty():
				continue
			if not quest_states.has(quest_id):
				return false
			var qrow: Dictionary = quest_states[quest_id]
			if String(qrow.get("stage", "")) != expected_stage:
				return false

	return true

static func can_trigger(event: Dictionary, trigger_counts: Dictionary) -> bool:
	var key := _event_key(event)
	var used := int(trigger_counts.get(key, 0))
	if bool(event.get("once_per_run", false)) and used >= 1:
		return false
	var max_triggers := int(event.get("max_triggers", -1))
	if max_triggers >= 0 and used >= max_triggers:
		return false

	var trigger := String(event.get("trigger", "always"))
	if trigger == "always":
		return true
	if trigger == "chance":
		var chance := clampf(float(event.get("chance", 1.0)), 0.0, 1.0)
		return randf() <= chance
	return false

static func choose_weighted(events: Array[Dictionary]) -> Dictionary:
	if events.is_empty():
		return {}
	var total := 0.0
	for event in events:
		total += maxf(0.0, float(event.get("weight", 1.0)))
	if total <= 0.0001:
		return events[0]

	var roll := randf() * total
	var acc := 0.0
	for event in events:
		acc += maxf(0.0, float(event.get("weight", 1.0)))
		if roll <= acc:
			return event
	return events[events.size() - 1]

static func _normalize_event(event: Dictionary, fallback_id: String) -> Dictionary:
	return {
		"id": String(event.get("id", fallback_id)),
		"event_id": String(event.get("event_id", "")),
		"override_keys": event.get("override_keys", PackedStringArray()),
		"pool": String(event.get("pool", "")),
		"weight": float(event.get("weight", 1.0)),
		"trigger": String(event.get("trigger", "always")),
		"chance": float(event.get("chance", 1.0)),
		"once_per_run": bool(event.get("once_per_run", false)),
		"max_triggers": int(event.get("max_triggers", -1)),
		"conditions": event.get("conditions", {}),
		"title": String(event.get("title", "Unknown Event")),
		"description": String(event.get("description", "")),
		"dialogue_id": String(event.get("dialogue_id", "")),
		"effects": event.get("effects", {}),
		"combat_scene": String(event.get("combat_scene", "")),
		"combat_payload": event.get("combat_payload", {}),
	}

static func _merge_event_with_keys(base_event: Dictionary, ref_event: Dictionary) -> Dictionary:
	var merged: Dictionary = base_event.duplicate(true)
	var override_keys: PackedStringArray = ref_event.get("override_keys", PackedStringArray())
	if override_keys.is_empty():
		for key in ref_event.keys():
			override_keys.append(String(key))

	for key_name in override_keys:
		var key := String(key_name)
		if key == "event_id" or key == "override_keys":
			continue
		if not ref_event.has(key):
			continue
		if key == "conditions" or key == "effects" or key == "combat_payload":
			var base_val: Variant = merged.get(key, {})
			var ref_val: Variant = ref_event.get(key, {})
			if typeof(base_val) == TYPE_DICTIONARY and typeof(ref_val) == TYPE_DICTIONARY:
				merged[key] = _merge_dict(base_val, ref_val)
				continue
		merged[key] = ref_event[key]
	merged.erase("override_keys")
	return merged

static func _merge_dict(a: Dictionary, b: Dictionary) -> Dictionary:
	var out: Dictionary = a.duplicate(true)
	for key in b.keys():
		out[key] = b[key]
	return out

static func event_key(event: Dictionary) -> String:
	return _event_key(event)

static func _event_key(event: Dictionary) -> String:
	var event_id := String(event.get("event_id", "")).strip_edges()
	if not event_id.is_empty():
		return event_id
	var id := String(event.get("id", "")).strip_edges()
	return id if not id.is_empty() else "unknown_event"
