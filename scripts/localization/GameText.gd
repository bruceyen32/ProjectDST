## GameText.gd — 從 CSV 提供簡單多語系查表
class_name GameText
extends RefCounted

const STRINGS_CSV := "res://resources/text/game_strings.csv"
const EXTRA_STRINGS_CSV := "res://resources/text/battle_dialogue_strings.csv"
## Long-form story dialogue deliberately lives apart from interface and battle
## strings, so narrative writing can grow without turning the general table
## into an unmanageable document.
const STORY_DIALOGUE_STRINGS_CSV := "res://resources/text/story_dialogue_strings.csv"

static var _loaded: bool = false
static var _table: Dictionary = {}
static var _headers: Array = []

static func reload() -> void:
	_loaded = false
	_table.clear()
	_headers.clear()
	_ensure_loaded()

static func text(key: String, fallback: String = "") -> String:
	if key == "":
		return fallback

	# Prefer Godot's translation resources (.translation) in exported builds.
	var translated := String(TranslationServer.translate(key)).strip_edges()
	if translated != "" and translated != key:
		return translated

	# Fallback: legacy CSV table lookup.
	_ensure_loaded()
	if not _table.has(key):
		return fallback if fallback != "" else key

	var row: Dictionary = _table[key]
	var locale := TranslationServer.get_locale()
	var value := _pick_locale_value(row, locale)
	if value != "":
		return value
	return fallback if fallback != "" else key

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_load_source(STRINGS_CSV)
	_load_source(EXTRA_STRINGS_CSV)
	_load_source(STORY_DIALOGUE_STRINGS_CSV)

static func _load_source(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("Failed to open strings CSV: %s" % path)
		return

	_headers = file.get_csv_line()
	if _headers.is_empty():
		push_error("Strings CSV header is empty: %s" % STRINGS_CSV)
		return

	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		if row.size() == 1 and String(row[0]).strip_edges() == "":
			continue
		var key := _value_by_name(_headers, row, "keys")
		if key == "":
			key = _value_by_name(_headers, row, "key")
		if key == "" or key.begins_with("#"):
			continue

		var entry: Dictionary = {}
		for column in _headers:
			var column_name := String(column)
			if column_name == "key" or column_name == "keys":
				continue
			entry[column_name] = _value_by_name(_headers, row, column_name)
		if _table.has(key):
			push_error("Duplicate strings key '%s' in %s" % [key, path])
			continue
		_table[key] = entry

static func _pick_locale_value(row: Dictionary, locale: String) -> String:
	if row.has(locale):
		var exact := String(row[locale]).strip_edges()
		if exact != "":
			return exact

	var lang := locale.get_slice("_", 0)
	if row.has(lang):
		var direct_lang := String(row[lang]).strip_edges()
		if direct_lang != "":
			return direct_lang

	for candidate in row.keys():
		var candidate_key := String(candidate)
		if candidate_key.begins_with(lang):
			var partial := String(row[candidate_key]).strip_edges()
			if partial != "":
				return partial

	for fallback_key in ["zh_TW", "en"]:
		if row.has(fallback_key):
			var fallback_value := String(row[fallback_key]).strip_edges()
			if fallback_value != "":
				return fallback_value

	return ""

static func _value_by_name(header: Array, row: Array, name: String) -> String:
	var idx := header.find(name)
	if idx == -1:
		return ""
	if idx >= row.size():
		return ""
	return String(row[idx]).strip_edges()
