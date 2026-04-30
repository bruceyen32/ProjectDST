extends RefCounted

const TUNING_CSV := "res://resources/config/battle_skill_tuning.csv"

static var _rows: Dictionary = {}

static func get_int(system: String, group: String, key: String, fallback: int) -> int:
	_ensure_loaded()
	var value = _get_value(system, group, key)
	if value == null:
		return fallback
	return int(value)

static func get_float(system: String, group: String, key: String, fallback: float) -> float:
	_ensure_loaded()
	var value = _get_value(system, group, key)
	if value == null:
		return fallback
	return float(value)

static func _get_value(system: String, group: String, key: String) -> Variant:
	var system_key := system.strip_edges().to_lower()
	var group_key := group.strip_edges().to_lower()
	var key_name := key.strip_edges().to_lower()
	if system_key == "" or group_key == "" or key_name == "":
		return null
	if not _rows.has(system_key):
		return null
	var system_rows: Dictionary = _rows[system_key] as Dictionary
	if not system_rows.has(group_key):
		return null
	var group_rows: Dictionary = system_rows[group_key] as Dictionary
	if not group_rows.has(key_name):
		return null
	return group_rows[key_name]

static func _ensure_loaded() -> void:
	if not _rows.is_empty():
		return
	_rows = _load_rows(TUNING_CSV)

static func _load_rows(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("Battle tuning CSV not found: %s" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		push_warning("Battle tuning CSV header is empty: %s" % csv_path)
		return result

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var system := _value_by_name(header, row, "system").to_lower()
		var group := _value_by_name(header, row, "group").to_lower()
		var key := _value_by_name(header, row, "key").to_lower()
		var raw_value := _value_by_name(header, row, "value")
		if system == "" or group == "" or key == "":
			continue
		if system.begins_with("#"):
			continue

		if not result.has(system):
			result[system] = {}
		var system_rows: Dictionary = result[system] as Dictionary
		if not system_rows.has(group):
			system_rows[group] = {}
		var group_rows: Dictionary = system_rows[group] as Dictionary
		group_rows[key] = _parse_value(raw_value)

	return result

static func _parse_value(text: String) -> Variant:
	var raw := text.strip_edges()
	if raw == "":
		return ""
	if raw.contains("."):
		return raw.to_float()
	return raw.to_int()

static func _value_by_name(header: PackedStringArray, row: PackedStringArray, key: String) -> String:
	var idx := header.find(key)
	if idx == -1:
		return ""
	if idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()
