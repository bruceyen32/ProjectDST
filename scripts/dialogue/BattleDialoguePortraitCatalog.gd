class_name BattleDialoguePortraitCatalog
extends RefCounted

const UnitVisualLoader = preload("res://scripts/units/UnitVisualDataLoader.gd")
const VARIANTS_PATH := "res://resources/visual/units/dialogue_portrait_variants.csv"
const FRAMING_PATH := "res://resources/visual/units/dialogue_portrait_framing.json"

var _variants: Dictionary = {}
var _framing: Dictionary = {}

func _init() -> void:
	_reload()

func resolve(unit_id: String, emotion: String, slot_name: String = "any") -> Dictionary:
	var normalized_id := unit_id.strip_edges().to_lower()
	var normalized_emotion := emotion.strip_edges().to_lower()
	var normalized_slot := slot_name.strip_edges().to_lower()
	if normalized_emotion.is_empty(): normalized_emotion = "neutral"
	if normalized_slot.is_empty(): normalized_slot = "any"
	var variant: Dictionary = _variants.get("%s:%s:%s" % [normalized_id, normalized_emotion, normalized_slot], {})
	if variant.is_empty(): variant = _variants.get("%s:neutral:%s" % [normalized_id, normalized_slot], {})
	if variant.is_empty(): variant = _variants.get("%s:%s:any" % [normalized_id, normalized_emotion], {})
	if variant.is_empty(): variant = _variants.get("%s:neutral:any" % normalized_id, {})
	if not variant.is_empty():
		var texture = load(String(variant.get("texture_path", "")))
		if texture is Texture2D:
			return {
				"texture": texture,
				"offset": variant.get("offset", Vector2.ZERO),
				"scale": variant.get("scale", Vector2.ONE),
				"resolved_emotion": String(variant.get("emotion", "neutral")),
				"framing": _framing.get(String(variant.get("texture_path", "")).get_file(), {}),
			}
	var visual = UnitVisualLoader.find_for_unit_id(normalized_id)
	if visual != null and visual.dialogue_portrait != null:
		return {"texture": visual.dialogue_portrait, "offset": Vector2.ZERO, "scale": Vector2.ONE, "resolved_emotion": "neutral"}
	return {}

func _reload() -> void:
	_variants.clear()
	var framing_file := FileAccess.open(FRAMING_PATH, FileAccess.READ)
	if framing_file != null:
		var parsed: Variant = JSON.parse_string(framing_file.get_as_text())
		if parsed is Dictionary: _framing = parsed
	var file := FileAccess.open(VARIANTS_PATH, FileAccess.READ)
	if file == null:
		push_warning("DialoguePortraitCatalog: failed to open %s" % VARIANTS_PATH)
		return
	var header := file.get_csv_line()
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty() or (row.size() == 1 and String(row[0]).strip_edges().is_empty()): continue
		var unit_id := _column(header, row, "unit_id").to_lower()
		var emotion := _column(header, row, "emotion").to_lower()
		var slot_name := _column(header, row, "slot").to_lower()
		var texture_path := _column(header, row, "texture_path")
		if unit_id.is_empty() or emotion.is_empty() or texture_path.is_empty(): continue
		if slot_name.is_empty(): slot_name = "any"
		_variants["%s:%s:%s" % [unit_id, emotion, slot_name]] = {
			"emotion": emotion,
			"texture_path": texture_path,
			"offset": _parse_vec2(_column(header, row, "offset"), Vector2.ZERO),
			"scale": _parse_vec2(_column(header, row, "scale"), Vector2.ONE),
		}

func _column(header: Array, row: Array, name: String) -> String:
	var index := header.find(name)
	return String(row[index]).strip_edges() if index >= 0 and index < row.size() else ""

func _parse_vec2(text: String, fallback: Vector2) -> Vector2:
	var parts := text.split(",", false)
	if parts.size() != 2: return fallback
	var x := String(parts[0]).strip_edges()
	var y := String(parts[1]).strip_edges()
	if not x.is_valid_float() or not y.is_valid_float(): return fallback
	return Vector2(float(x), float(y))
