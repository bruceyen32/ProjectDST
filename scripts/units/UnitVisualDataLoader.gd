## UnitVisualDataLoader.gd — 從 unit_visual_catalog.csv 載入單位視覺
extends RefCounted

const CATALOG_CSV := "res://resources/visual/units/unit_visual_catalog.csv"

static var _cache: Dictionary = {}  # visual_id -> UnitVisualData


static func find_visual(visual_id: String) -> UnitVisualData:
	var key := visual_id.strip_edges().to_lower()
	if key == "":
		return null
	_ensure_loaded()
	if not _cache.has(key):
		return null
	return _cache[key] as UnitVisualData


static func find_for_unit_id(unit_id: String) -> UnitVisualData:
	## 慣例：未指定 visual_id 時嘗試 unit_id 同名
	return find_visual(unit_id)


static func reload() -> void:
	_cache.clear()
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if not _cache.is_empty():
		return
	_cache = _load_all(CATALOG_CSV)


static func _load_all(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("UnitVisualDataLoader: failed to open %s" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		push_warning("UnitVisualDataLoader: empty header in %s" % csv_path)
		return result

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var id := _col(header, row, "visual_id").to_lower()
		if id == "" or id.begins_with("#"):
			continue

		var v := UnitVisualData.new()
		v.visual_id = id
		v.facing_mode = _parse_facing(_col(header, row, "facing_mode"))
		v.sprite_offset = _parse_vec2(_col(header, row, "sprite_offset"), Vector2(0, -16))
		v.sprite_scale = _parse_vec2(_col(header, row, "sprite_scale"), Vector2(1.0, 1.0))
		v.body_height_px = _to_float(_col(header, row, "body_height_px"), 36.0)
		v.shadow_offset = _parse_vec2(_col(header, row, "shadow_offset"), Vector2.ZERO)
		v.battle_texture_filter = _parse_texture_filter(_col(header, row, "battle_texture_filter"))
		v.battle_spritesheet_hframes = _to_int(_col(header, row, "battle_spritesheet_hframes"), 0)
		v.battle_spritesheet_vframes = _to_int(_col(header, row, "battle_spritesheet_vframes"), 1)
		v.frame_offsets = _parse_vec2_array(_col(header, row, "frame_offsets"))
		v.dir_row_indices = _parse_int_array(_col(header, row, "dir_row_indices"))
		v.battle_texture_path = _col(header, row, "battle_texture_path")
		v.battle_sprite_frames_path = _col(header, row, "battle_sprite_frames_path")
		v.portrait_path = _col(header, row, "portrait_path")
		v.dialogue_portrait_path = _col(header, row, "dialogue_portrait_path")
		v.ui_icon_path = _col(header, row, "ui_icon_path")
		v.resolve_textures_from_paths()
		result[id] = v

	return result


static func _parse_facing(text: String) -> UnitVisualData.FacingMode:
	match text.strip_edges().to_lower():
		"three_dir_flip", "3dir":
			return UnitVisualData.FacingMode.THREE_DIR_FLIP
		"flip_x", "flip_x_only", "2dir":
			return UnitVisualData.FacingMode.FLIP_X_ONLY
		_:
			return UnitVisualData.FacingMode.SIX_DIR


static func _parse_texture_filter(text: String) -> CanvasItem.TextureFilter:
	if text.strip_edges().to_lower() == "nearest":
		return CanvasItem.TEXTURE_FILTER_NEAREST
	return CanvasItem.TEXTURE_FILTER_LINEAR


static func _parse_vec2(text: String, fallback: Vector2) -> Vector2:
	var t := text.strip_edges()
	if t == "":
		return fallback
	var parts := t.split(",", false)
	if parts.size() < 2:
		return fallback
	return Vector2(_to_float(parts[0], fallback.x), _to_float(parts[1], fallback.y))


static func _parse_vec2_array(text: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var t := text.strip_edges()
	if t == "":
		return out
	for token in t.split("|", false):
		var pair := token.strip_edges()
		if pair == "":
			out.append(Vector2.ZERO)
		else:
			out.append(_parse_vec2(pair, Vector2.ZERO))
	return out


static func _parse_int_array(text: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	var t := text.strip_edges()
	if t == "":
		return out
	for token in t.split(",", false):
		var val := token.strip_edges()
		if val != "" and val.is_valid_int():
			out.append(int(val))
	return out


static func _to_float(text: String, fallback: float) -> float:
	var t := text.strip_edges()
	if t == "" or not t.is_valid_float():
		return fallback
	return float(t)


static func _to_int(text: String, fallback: int) -> int:
	var t := text.strip_edges()
	if t == "" or not t.is_valid_int():
		return fallback
	return int(t)


static func _col(header: Array, row: Array, name: String) -> String:
	var idx := header.find(name)
	if idx == -1 or idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()
