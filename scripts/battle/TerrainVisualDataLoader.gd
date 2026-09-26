## TerrainVisualDataLoader.gd — terrain_visual_catalog.csv
extends RefCounted

const CATALOG_CSV := "res://resources/visual/terrain/terrain_visual_catalog.csv"

static var _cache: Dictionary = {}


static func find_visual(terrain_id: String) -> TerrainVisualData:
	var key := terrain_id.strip_edges().to_lower()
	if key == "":
		key = "plains"
	_ensure_loaded()
	if not _cache.has(key):
		return null
	return _cache[key] as TerrainVisualData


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
		push_warning("TerrainVisualDataLoader: failed to open %s" % csv_path)
		return result

	var header := file.get_csv_line()
	if header.is_empty():
		return result

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue

		var id := _col(header, row, "terrain_id").to_lower()
		if id == "" or id.begins_with("#"):
			continue

		var v := TerrainVisualData.new()
		v.terrain_id = id
		v.top_texture_paths = _split_paths(_col(header, row, "top_texture_paths"))
		v.edge_texture_path = _col(header, row, "edge_texture_path")
		v.obstacle_top_path = _col(header, row, "obstacle_top_path")
		v.obstacle_side_path = _col(header, row, "obstacle_side_path")
		v.ramp_texture_path = _col(header, row, "ramp_texture_path")
		v.fallback_color = _parse_color(_col(header, row, "fallback_color"), v.fallback_color)
		v.edge_color_fallback = _parse_color(_col(header, row, "edge_color_fallback"), Color(0, 0, 0, 0))
		v.use_checker_tint = _col(header, row, "use_checker_tint") != "0"
		var decoration_path := _col(header, row, "decoration_texture_path")
		if decoration_path != "":
			v.decoration_texture = load(decoration_path) as Texture2D
		v.decoration_density = clampf(_to_float(_col(header, row, "decoration_density"), 0.22), 0.0, 1.0)
		v.resolve_textures_from_paths()
		result[id] = v

	return result


static func _split_paths(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	if text.strip_edges() == "":
		return out
	for token in text.split("|", false):
		var p := String(token).strip_edges()
		if p != "":
			out.append(p)
	return out


static func _parse_color(text: String, fallback: Color) -> Color:
	var t := text.strip_edges()
	if t == "":
		return fallback
	# 支援 "r,g,b,a" 0-1 或 0-255
	var parts := t.split(",", false)
	if parts.size() < 3:
		return fallback
	var r := _to_float(parts[0], fallback.r)
	var g := _to_float(parts[1], fallback.g)
	var b := _to_float(parts[2], fallback.b)
	var a := fallback.a
	if parts.size() >= 4:
		a = _to_float(parts[3], fallback.a)
	if r > 1.0 or g > 1.0 or b > 1.0:
		r /= 255.0
		g /= 255.0
		b /= 255.0
	if a > 1.0:
		a /= 255.0
	return Color(r, g, b, a)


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
