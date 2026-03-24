## ClassDataLoader.gd — 從 class_data.csv 載入職業資料
## 以 lazy-load 單例方式快取，所有查詢皆透過 find_class(class_id)。

extends RefCounted

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
# ClassData 透過其 class_name 宣告已全域可用，不需要 preload

const CLASS_DATA_CSV := "res://resources/units/classes/class_data.csv"

static var _classes: Dictionary = {}   # key: String(class_id) → ClassData

## 回傳指定職業資料；找不到回傳 null。
static func find_class(class_id: String) -> ClassData:
	var key := class_id.strip_edges().to_lower()
	if key == "":
		return null
	_ensure_loaded()
	if not _classes.has(key):
		push_warning("ClassDataLoader: unknown class_id '%s'" % key)
		return null
	return _classes[key] as ClassData

static func _ensure_loaded() -> void:
	if not _classes.is_empty():
		return
	_classes = _load_all(CLASS_DATA_CSV)

static func _load_all(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_error("ClassDataLoader: failed to open '%s'" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		push_error("ClassDataLoader: header empty in '%s'" % csv_path)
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

		var cd := ClassData.new()
		cd.class_id        = id
		cd.display_name_key = _col(header, row, "class_name_key")
		cd.fallback_name   = _col(header, row, "fallback_class_name")
		cd.description_key = _col(header, row, "description_key")
		cd.primary_stat    = _parse_primary_stat(_col(header, row, "primary_stat"))
		cd.base_skills     = _parse_skill_ids(_col(header, row, "skill_ids"))

		result[id] = cd

	return result

# ── 技能 ID 字串解析（格式同 unit_data.csv，用 | 分隔） ─────────
static func _parse_skill_ids(text: String) -> Array:
	var out: Array = []
	if text == "":
		return out
	for token in text.split("|", false):
		var key := token.strip_edges().to_lower()
		if key == "":
			continue
		var skill := SkillDataCsvLoader.load_skill(key)
		if skill != null:
			out.append(skill)
	return out

# ── 主屬性字串轉 enum ─────────────────────────────────────────
static func _parse_primary_stat(text: String) -> ClassData.PrimaryStat:
	match text.strip_edges().to_lower():
		"dex": return ClassData.PrimaryStat.DEX
		"int": return ClassData.PrimaryStat.INT
		_:     return ClassData.PrimaryStat.STR

# ── CSV 工具 ──────────────────────────────────────────────────
static func _col(header: Array, row: Array, name: String) -> String:
	var idx := header.find(name)
	if idx == -1 or idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()
