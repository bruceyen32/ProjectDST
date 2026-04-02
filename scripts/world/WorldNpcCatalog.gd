extends RefCounted
class_name WorldNpcCatalog

static func load_catalog(path: String) -> Dictionary:
	var result := {
		"ok": false,
		"town": [],
		"areas": {},
		"area_enemies": {},
		"errors": PackedStringArray(),
		"warnings": PackedStringArray(),
	}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		result["errors"].append("WorldNpcCatalog: failed to open npc file: %s" % path)
		return result

	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		result["errors"].append("WorldNpcCatalog: npc file root must be object: %s" % path)
		return result

	var root: Dictionary = parsed
	result["town"] = _normalize_entries(root.get("town", []), "town", result["warnings"])

	var normalized_areas: Dictionary = {}
	var areas_raw: Variant = root.get("areas", {})
	if typeof(areas_raw) == TYPE_DICTIONARY:
		var areas: Dictionary = areas_raw
		for area_id in areas.keys():
			var key := String(area_id).strip_edges()
			if key.is_empty():
				continue
			normalized_areas[key] = _normalize_entries(areas.get(area_id, []), "areas.%s" % key, result["warnings"])
	else:
		result["warnings"].append("WorldNpcCatalog: areas must be object, got %s" % typeof(areas_raw))

	result["areas"] = normalized_areas

	var normalized_area_enemies: Dictionary = {}
	var area_enemies_raw: Variant = root.get("area_enemies", {})
	if typeof(area_enemies_raw) == TYPE_DICTIONARY:
		var ae: Dictionary = area_enemies_raw
		for area_id in ae.keys():
			var key := String(area_id).strip_edges()
			if key.is_empty():
				continue
			normalized_area_enemies[key] = _normalize_enemy_entries(ae.get(area_id, []), "area_enemies.%s" % key, result["warnings"])
	result["area_enemies"] = normalized_area_enemies
	result["ok"] = true
	return result

static func get_town_npcs(catalog: Dictionary, event_bus: Node, unit_data_by_id: Dictionary = {}) -> Array[Dictionary]:
	var entries: Array[Dictionary] = catalog.get("town", [])
	return _filter_by_conditions(entries, event_bus, unit_data_by_id)

static func get_area_npcs(catalog: Dictionary, area_id: String, event_bus: Node, unit_data_by_id: Dictionary = {}) -> Array[Dictionary]:
	var areas: Dictionary = catalog.get("areas", {})
	if not areas.has(area_id):
		return []
	var entries: Array[Dictionary] = areas[area_id]
	return _filter_by_conditions(entries, event_bus, unit_data_by_id)

static func _normalize_entries(raw_entries: Variant, context: String, warnings: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw_entries) != TYPE_ARRAY:
		warnings.append("WorldNpcCatalog: %s must be array" % context)
		return out

	var rows: Array = raw_entries
	for i in range(rows.size()):
		var row_raw: Variant = rows[i]
		if typeof(row_raw) != TYPE_DICTIONARY:
			warnings.append("WorldNpcCatalog: %s[%d] is not object; skipped" % [context, i])
			continue
		var row: Dictionary = row_raw
		var id := String(row.get("id", "")).strip_edges()
		var title := String(row.get("title", "")).strip_edges()
		var cell := _parse_cell(row.get("cell", null))
		if id.is_empty() or title.is_empty() or cell == Vector2i(-1, -1):
			warnings.append("WorldNpcCatalog: %s[%d] missing id/title/cell; skipped" % [context, i])
			continue
		out.append({
			"cell": cell,
			"data": {
				"id": id,
				"unit_id": String(row.get("unit_id", "")),
				"title_key": String(row.get("title_key", "")),
				"title": title,
				"desc_key": String(row.get("desc_key", "")),
				"desc": String(row.get("desc", "")),
				"primary_key": String(row.get("primary_key", "")),
				"primary": String(row.get("primary", "Interact")),
				"secondary_key": String(row.get("secondary_key", "")),
				"secondary": String(row.get("secondary", "Leave")),
				"visual_team": int(row.get("visual_team", -1)),
				"required_quest_states": row.get("required_quest_states", []),
				"required_quest_stages": row.get("required_quest_stages", []),
			},
		})
	return out

static func _filter_by_conditions(entries: Array[Dictionary], event_bus: Node, unit_data_by_id: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var data: Dictionary = row.get("data", {})
		if not _passes_conditions(data, event_bus):
			continue
		var resolved: Dictionary = _resolve_actor_data(data, unit_data_by_id)
		row["data"] = resolved
		out.append(row)
	return out

static func _passes_conditions(data: Dictionary, event_bus: Node) -> bool:
	if event_bus == null or not event_bus.has_method("get_quest_state"):
		var req_states: Array = data.get("required_quest_states", [])
		var req_stages: Array = data.get("required_quest_stages", [])
		return req_states.is_empty() and req_stages.is_empty()

	var required_quest_states: Variant = data.get("required_quest_states", [])
	if typeof(required_quest_states) == TYPE_ARRAY:
		for row_raw in required_quest_states:
			if typeof(row_raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = row_raw
			var quest_id := String(row.get("quest_id", "")).strip_edges()
			var expected_state := String(row.get("state", "")).strip_edges()
			if quest_id.is_empty() or expected_state.is_empty():
				continue
			var qrow: Dictionary = event_bus.get_quest_state(quest_id)
			if qrow.is_empty() or String(qrow.get("state", "")) != expected_state:
				return false

	var required_quest_stages: Variant = data.get("required_quest_stages", [])
	if typeof(required_quest_stages) == TYPE_ARRAY:
		for row_raw in required_quest_stages:
			if typeof(row_raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = row_raw
			var quest_id := String(row.get("quest_id", "")).strip_edges()
			var expected_stage := String(row.get("stage", "")).strip_edges()
			if quest_id.is_empty() or expected_stage.is_empty():
				continue
			var qrow: Dictionary = event_bus.get_quest_state(quest_id)
			if qrow.is_empty() or String(qrow.get("stage", "")) != expected_stage:
				return false

	return true

static func _parse_cell(raw: Variant) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		return Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
	return Vector2i(-1, -1)

static func get_area_enemies(catalog: Dictionary, area_id: String, _event_bus: Node, unit_data_by_id: Dictionary = {}) -> Array[Dictionary]:
	var ae: Dictionary = catalog.get("area_enemies", {})
	if not ae.has(area_id):
		return []
	var out: Array[Dictionary] = []
	var entries: Array[Dictionary] = ae[area_id]
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = entry
		var data: Dictionary = row.get("data", {})
		var resolved: Dictionary = _resolve_actor_data(data, unit_data_by_id)
		var enemy_unit_ids_out: Array[String] = []
		var raw_ids = resolved.get("enemy_unit_ids", [])
		if typeof(raw_ids) == TYPE_ARRAY:
			for eid in raw_ids:
				enemy_unit_ids_out.append(String(eid))
		resolved["enemy_unit_ids"] = enemy_unit_ids_out
		row["data"] = resolved
		out.append(row)
	return out

static func _normalize_enemy_entries(raw_entries: Variant, context: String, warnings: PackedStringArray) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(raw_entries) != TYPE_ARRAY:
		warnings.append("WorldNpcCatalog: %s must be array" % context)
		return out
	var rows: Array = raw_entries
	for i in range(rows.size()):
		var row_raw: Variant = rows[i]
		if typeof(row_raw) != TYPE_DICTIONARY:
			warnings.append("WorldNpcCatalog: %s[%d] is not object; skipped" % [context, i])
			continue
		var row: Dictionary = row_raw
		var id := String(row.get("id", "")).strip_edges()
		var title := String(row.get("title", "")).strip_edges()
		var cell := _parse_cell(row.get("cell", null))
		if id.is_empty() or title.is_empty() or cell == Vector2i(-1, -1):
			warnings.append("WorldNpcCatalog: %s[%d] missing id/title/cell; skipped" % [context, i])
			continue
		var enemy_unit_ids: Array[String] = []
		var raw_ids = row.get("enemy_unit_ids", [])
		if typeof(raw_ids) == TYPE_ARRAY:
			for eid in raw_ids:
				enemy_unit_ids.append(String(eid))
		out.append({
			"cell": cell,
			"data": {
				"id": id,
				"unit_id": String(row.get("unit_id", "")),
				"title_key": String(row.get("title_key", "")),
				"title": title,
				"desc_key": String(row.get("desc_key", "")),
				"desc": String(row.get("desc", "")),
				"primary_key": String(row.get("primary_key", "")),
				"primary": String(row.get("primary", "Engage")),
				"secondary_key": String(row.get("secondary_key", "")),
				"secondary": String(row.get("secondary", "Withdraw")),
				"visual_team": int(row.get("visual_team", -1)),
				"enemy_unit_ids": enemy_unit_ids,
				"aggro_radius": int(row.get("aggro_radius", 0)),
				"encounter_id": String(row.get("encounter_id", id)),
			},
		})
	return out

static func _resolve_actor_data(data: Dictionary, unit_data_by_id: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	var unit_id := String(out.get("unit_id", "")).strip_edges()
	if unit_id == "":
		unit_id = String(out.get("id", "")).strip_edges()
	out["unit_id"] = unit_id

	var unit_data = unit_data_by_id.get(unit_id, null)
	if unit_data != null:
		out["visual_team"] = int(unit_data.team)
		var display_name := String(unit_data.unit_name).strip_edges()
		if display_name == "":
			display_name = String(out.get("title", "")).strip_edges()
		if display_name == "":
			display_name = unit_id
		out["title"] = GameText.text(String(out.get("title_key", "")), display_name)
	else:
		if int(out.get("visual_team", -1)) < 0:
			out["visual_team"] = 0
		var fallback_title := String(out.get("title", "")).strip_edges()
		if fallback_title == "":
			fallback_title = unit_id if unit_id != "" else "NPC"
		out["title"] = GameText.text(String(out.get("title_key", "")), fallback_title)

	out["desc"] = GameText.text(String(out.get("desc_key", "")), String(out.get("desc", "")))
	out["primary"] = GameText.text(String(out.get("primary_key", "")), String(out.get("primary", "Interact")))
	out["secondary"] = GameText.text(String(out.get("secondary_key", "")), String(out.get("secondary", "Leave")))

	return out
