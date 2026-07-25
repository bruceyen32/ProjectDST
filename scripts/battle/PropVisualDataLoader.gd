## PropVisualDataLoader.gd — prop_visual_catalog.csv
extends RefCounted

const CATALOG_CSV := "res://resources/visual/props/prop_visual_catalog.csv"

static var _cache: Dictionary = {}  # prop_id -> PropVisualData
static var _by_type_variant: Dictionary = {}  # "tree:0" -> PropVisualData


static func find_visual(prop_id: String) -> PropVisualData:
	var key := prop_id.strip_edges().to_lower()
	if key == "":
		return null
	_ensure_loaded()
	if not _cache.has(key):
		return null
	return _cache[key] as PropVisualData


static func find_by_type_variant(object_type: String, variant: int = 0) -> PropVisualData:
	_ensure_loaded()
	var key := "%s:%d" % [object_type.strip_edges().to_lower(), variant]
	if _by_type_variant.has(key):
		return _by_type_variant[key] as PropVisualData
	# fallback variant 0
	var fallback := "%s:0" % object_type.strip_edges().to_lower()
	if _by_type_variant.has(fallback):
		return _by_type_variant[fallback] as PropVisualData
	return null


static func find_for_object_type_enum(object_type_enum: int, variant: int = 0) -> PropVisualData:
	var type_name := "tree"
	match object_type_enum:
		1:
			type_name = "rock"
		2:
			type_name = "building"
		_:
			type_name = "tree"
	return find_by_type_variant(type_name, variant)


static func reload() -> void:
	_cache.clear()
	_by_type_variant.clear()
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if not _cache.is_empty():
		return
	_load_all(CATALOG_CSV)


static func _load_all(csv_path: String) -> void:
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("PropVisualDataLoader: failed to open %s" % csv_path)
		return

	var header := file.get_csv_line()
	if header.is_empty():
		return

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var id := _col(header, row, "prop_id").to_lower()
		if id == "" or id.begins_with("#"):
			continue

		var v := PropVisualData.new()
		v.prop_id = id
		v.object_type = _col(header, row, "object_type").to_lower()
		if v.object_type == "":
			v.object_type = "tree"
		v.variant = _to_int(_col(header, row, "variant"), 0)
		v.texture_path = _col(header, row, "texture_path")
		v.offset = _parse_vec2(_col(header, row, "offset"), Vector2(0, -8))
		v.y_sort_offset = _to_float(_col(header, row, "y_sort_offset"), 0.0)
		v.blocks_los = _col(header, row, "blocks_los") == "1"
		v.footprint_radius = _to_int(_col(header, row, "footprint_radius"), 0)
		v.resolve_textures_from_paths()

		_cache[id] = v
		var tv_key := "%s:%d" % [v.object_type, v.variant]
		_by_type_variant[tv_key] = v


static func _parse_vec2(text: String, fallback: Vector2) -> Vector2:
	var t := text.strip_edges()
	if t == "":
		return fallback
	var parts := t.split(",", false)
	if parts.size() < 2:
		return fallback
	return Vector2(_to_float(parts[0], fallback.x), _to_float(parts[1], fallback.y))


static func _to_int(text: String, fallback: int) -> int:
	var t := text.strip_edges()
	if t == "" or not t.is_valid_int():
		return fallback
	return int(t)


static func _to_float(text: String, fallback: float) -> float:
	var t := text.strip_edges()
	if t == "" or not t.is_valid_float():
		return fallback
	return float(t)


static func _col(header: Array, row: Array, name: String) -> String:
	var idx := header.find(name)
	if idx == -1 or idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()
