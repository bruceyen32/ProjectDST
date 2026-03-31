## EquipmentDataCsvLoader.gd — 從 CSV 載入裝備資料
## 提供靜態快取查詢，避免重複解析檔案

extends RefCounted

const EQUIPMENT_DATA_CSV := "res://resources/units/equipment/equipment_data.csv"

static var _cache: Dictionary = {}

## 取得單筆裝備資料（自動快取）
static func find_equipment(equipment_id: String) -> EquipmentData:
	var key := equipment_id.strip_edges().to_lower()
	if key == "":
		return null
	_ensure_loaded()
	if _cache.has(key):
		return _cache[key]
	push_warning("EquipmentDataCsvLoader: unknown equipment_id '%s'" % equipment_id)
	return null

## 取得所有裝備資料（Dictionary: id → EquipmentData）
static func get_all() -> Dictionary:
	_ensure_loaded()
	return _cache.duplicate()

static func _ensure_loaded() -> void:
	if not _cache.is_empty():
		return
	_cache = load_equipment(EQUIPMENT_DATA_CSV)

static func load_equipment(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_error("EquipmentDataCsvLoader: Failed to open CSV: %s" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		push_error("EquipmentDataCsvLoader: CSV header is empty: %s" % csv_path)
		return result

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var id := _col(header, row, "id").to_lower()
		if id == "" or id.begins_with("#"):
			continue

		var eq := EquipmentData.new()
		eq.equipment_id       = id
		eq.fallback_name      = _col(header, row, "fallback_name")
		eq.display_name_key   = _col(header, row, "display_name_key")
		eq.description_key    = _col(header, row, "description_key")
		eq.equip_type         = _parse_equip_type(_col(header, row, "equip_type"))
		eq.req_str            = _to_int(_col(header, row, "req_str"), 0)
		eq.req_dex            = _to_int(_col(header, row, "req_dex"), 0)
		eq.req_con            = _to_int(_col(header, row, "req_con"), 0)
		eq.req_int            = _to_int(_col(header, row, "req_int"), 0)
		eq.req_wis            = _to_int(_col(header, row, "req_wis"), 0)
		eq.req_cha            = _to_int(_col(header, row, "req_cha"), 0)
		eq.bonus_max_hp       = _to_int(_col(header, row, "bonus_max_hp"), 0)
		eq.bonus_attack       = _to_int(_col(header, row, "bonus_attack"), 0)
		eq.bonus_defense      = _to_int(_col(header, row, "bonus_defense"), 0)
		eq.bonus_move_range   = _to_int(_col(header, row, "bonus_move_range"), 0)
		eq.bonus_speed        = _to_int(_col(header, row, "bonus_speed"), 0)
		eq.bonus_str          = _to_int(_col(header, row, "bonus_str"), 0)
		eq.bonus_dex          = _to_int(_col(header, row, "bonus_dex"), 0)
		eq.bonus_con          = _to_int(_col(header, row, "bonus_con"), 0)
		eq.bonus_int          = _to_int(_col(header, row, "bonus_int"), 0)
		eq.bonus_wis          = _to_int(_col(header, row, "bonus_wis"), 0)
		eq.bonus_cha          = _to_int(_col(header, row, "bonus_cha"), 0)
		eq.granted_skills     = _parse_skills(_col(header, row, "granted_skills"))

		result[id] = eq

	return result

# ── 輔助函式 ─────────────────────────────────────────────────────

static func _col(header: Array, row: Array, name: String) -> String:
	var idx := header.find(name)
	if idx == -1 or idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()

static func _to_int(text: String, fallback: int) -> int:
	if text.is_valid_int():
		return int(text)
	return fallback

static func _parse_equip_type(text: String) -> EquipmentData.EquipType:
	match text.to_lower():
		"head":      return EquipmentData.EquipType.HEAD
		"body":      return EquipmentData.EquipType.BODY
		"hands":     return EquipmentData.EquipType.HANDS
		"feet":      return EquipmentData.EquipType.FEET
		"left_hand": return EquipmentData.EquipType.LEFT_HAND
		"right_hand": return EquipmentData.EquipType.RIGHT_HAND
		"necklace":  return EquipmentData.EquipType.NECKLACE
		"ring_1":    return EquipmentData.EquipType.RING_1
		"ring_2":    return EquipmentData.EquipType.RING_2
		"cloak":     return EquipmentData.EquipType.CLOAK
		_:
			push_warning("EquipmentDataCsvLoader: unknown equip_type '%s', defaulting to RIGHT_HAND" % text)
			return EquipmentData.EquipType.RIGHT_HAND

static func _parse_skills(text: String) -> Array:
	var out: Array = []
	if text == "":
		return out
	for part in text.split("|"):
		var s := part.strip_edges()
		if s != "":
			out.append(s)
	return out

const EquipmentData = preload("res://scripts/units/EquipmentData.gd")
