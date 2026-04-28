extends PanelContainer
class_name DraftSkillDropSlot

const GameText = preload("res://scripts/localization/GameText.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

signal draft_choice_dropped(unit_id: String, slot_index: int, payload: Dictionary)

var unit_id: String = ""
var slot_index: int = 0
var skill_id: String = ""
var skill_name: String = ""
var class_id: String = ""

@onready var _title_label: Label = %TitleLabel
@onready var _skill_label: Label = %SkillLabel
@onready var _class_tag_label: Label = %ClassTagLabel

func _ready() -> void:
	_refresh_visual()

func setup(new_unit_id: String, new_slot_index: int, new_skill_id: String, new_skill_name: String, new_class_id: String = "") -> void:
	unit_id = new_unit_id.strip_edges().to_lower()
	slot_index = new_slot_index
	skill_id = new_skill_id.strip_edges().to_lower()
	skill_name = new_skill_name
	class_id = new_class_id.strip_edges().to_lower()
	_refresh_visual()

func _refresh_visual() -> void:
	if _title_label != null:
		_title_label.text = "%s %d" % [GameText.text("roguelite.draft.slot.short", "Slot"), slot_index + 1]
	if _skill_label != null:
		if skill_id == "":
			_skill_label.text = GameText.text("roguelite.draft.slot.empty", "Empty")
			modulate = Color(1.0, 1.0, 1.0, 0.6)
			tooltip_text = _skill_label.text
		else:
			_skill_label.text = skill_name
			modulate = Color(1.0, 1.0, 1.0, 1.0)
			tooltip_text = _build_skill_tooltip(skill_id, skill_name)
	if _class_tag_label != null:
		if class_id != "":
			_class_tag_label.text = class_id.capitalize()
		else:
			_class_tag_label.text = ""

func _build_skill_tooltip(sid: String, fallback_name: String) -> String:
	var normalized_id := sid.strip_edges().to_lower()
	if normalized_id == "":
		return fallback_name
	var skill = SkillDataCsvLoader.load_skill(normalized_id)
	if skill == null:
		return fallback_name
	var name_text := String(skill.get_display_name())
	var desc_text := String(skill.get_display_description())
	if desc_text == "":
		return name_text
	return "%s\n%s" % [name_text, desc_text]

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var payload: Dictionary = data
	if String(payload.get("kind", "")) != "draft_choice_card":
		return false
	var target_unit_id := String(payload.get("target_unit_id", "")).strip_edges().to_lower()
	if target_unit_id == "":
		return false
	return target_unit_id == unit_id

func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	draft_choice_dropped.emit(unit_id, slot_index, data)
