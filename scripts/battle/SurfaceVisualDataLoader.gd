## SurfaceVisualDataLoader.gd — data-driven catalog for replaceable surface art.
extends RefCounted

const CATALOG_CSV := "res://resources/visual/surfaces/surface_visual_catalog.csv"
static var _cache: Dictionary = {}


static func find_visual(surface_id: String) -> SurfaceVisualData:
	var key := surface_id.strip_edges().to_lower()
	if key.is_empty() or key == "none":
		return null
	_ensure_loaded()
	return _cache.get(key, null) as SurfaceVisualData


static func reload() -> void:
	_cache.clear()
	_ensure_loaded()


static func _ensure_loaded() -> void:
	if _cache.is_empty():
		_cache = _load_all(CATALOG_CSV)


static func _load_all(csv_path: String) -> Dictionary:
	var result: Dictionary = {}
	var file := FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		push_warning("SurfaceVisualDataLoader: failed to open %s" % csv_path)
		return result
	var header := file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty() or (row.size() == 1 and String(row[0]).strip_edges().is_empty()):
			continue
		var id := _col(header, row, "surface_id").to_lower()
		if id.is_empty() or id.begins_with("#"):
			continue
		var visual := SurfaceVisualData.new()
		visual.surface_id = id
		visual.overlay_texture_path = _col(header, row, "overlay_texture_path")
		visual.overlay_modulate = _parse_color(_col(header, row, "overlay_modulate"), Color.WHITE)
		visual.world_size = _to_float(_col(header, row, "world_size"), 260.0)
		visual.base_tint_strength = clampf(_to_float(_col(header, row, "base_tint_strength"), 0.0), 0.0, 1.0)
		visual.edge_color = _parse_color(_col(header, row, "edge_color"), Color(1, 1, 1, 0))
		visual.edge_width = _to_float(_col(header, row, "edge_width"), 0.0)
		visual.effect_texture_path = _col(header, row, "effect_texture_path")
		visual.effect_frames = maxi(1, _to_int(_col(header, row, "effect_frames"), 1))
		visual.effect_fps = _to_float(_col(header, row, "effect_fps"), 0.0)
		visual.effect_density = clampf(_to_float(_col(header, row, "effect_density"), 0.0), 0.0, 1.0)
		visual.effect_height_in_hexes = _to_float(_col(header, row, "effect_height_in_hexes"), 1.0)
		visual.effect_modulate = _parse_color(_col(header, row, "effect_modulate"), Color.WHITE)
		visual.resolve_textures_from_paths()
		result[id] = visual
	return result


static func _parse_color(text: String, fallback: Color) -> Color:
	var parts := text.strip_edges().split(",", false)
	if parts.size() < 3:
		return fallback
	var color := Color(
		_to_float(parts[0], fallback.r),
		_to_float(parts[1], fallback.g),
		_to_float(parts[2], fallback.b),
		_to_float(parts[3], fallback.a) if parts.size() >= 4 else fallback.a
	)
	if color.r > 1.0 or color.g > 1.0 or color.b > 1.0:
		color.r /= 255.0
		color.g /= 255.0
		color.b /= 255.0
	if color.a > 1.0:
		color.a /= 255.0
	return color


static func _to_float(text: String, fallback: float) -> float:
	var value := text.strip_edges()
	return float(value) if value.is_valid_float() else fallback


static func _to_int(text: String, fallback: int) -> int:
	var value := text.strip_edges()
	return int(value) if value.is_valid_int() else fallback


static func _col(header: Array, row: Array, name: String) -> String:
	var index := header.find(name)
	return String(row[index]).strip_edges() if index >= 0 and index < row.size() else ""
