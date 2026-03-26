@tool
class_name LevelSpawnData
extends Resource

const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"

var unit_id: String = ""
@export var cell: Vector2i = Vector2i.ZERO

static var _cached_hint_string: String = ""

func _get_property_list() -> Array[Dictionary]:
	if _cached_hint_string.is_empty():
		_cached_hint_string = _build_unit_id_hint_string()
	return [{
		"name": "unit_id",
		"type": TYPE_STRING,
		"hint": PROPERTY_HINT_ENUM,
		"hint_string": _cached_hint_string,
		"usage": PROPERTY_USAGE_DEFAULT,
	}]

func _set(property: StringName, value: Variant) -> bool:
	if property == &"unit_id":
		unit_id = String(value).strip_edges()
		return true
	return false

func _get(property: StringName) -> Variant:
	if property == &"unit_id":
		return unit_id
	return null

func _build_unit_id_hint_string() -> String:
	var file := FileAccess.open(UNIT_DATA_CSV, FileAccess.READ)
	if file == null:
		return ""

	var header := file.get_csv_line()
	if header.is_empty():
		return ""

	var id_index := header.find("id")
	if id_index == -1:
		return ""

	var ids: Array[String] = []
	while not file.eof_reached():
		var row := file.get_csv_line()
		if id_index >= row.size():
			continue
		var id = String(row[id_index]).strip_edges()
		if id.is_empty() or id.begins_with("#"):
			continue
		ids.append(id)

	ids.sort()
	return ",".join(ids)
