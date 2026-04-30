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

const TAG_CHIP_BG := Color(0.18, 0.35, 0.58, 0.80)
const TAG_CHIP_TEXT := Color(0.82, 0.91, 1.0, 1.0)
const TOOLTIP_CONTENT_WIDTH := 220.0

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
			tooltip_text = " "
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
	var tags := SkillDataCsvLoader.get_skill_tags(normalized_id)
	var result := name_text
	if desc_text != "":
		result = "%s\n%s" % [result, desc_text]
	if not tags.is_empty():
		var tag_names: Array[String] = []
		for t in tags:
			var tag_text := SkillDataCsvLoader.get_localized_tag_text(String(t))
			if tag_text != "":
				tag_names.append(tag_text)
		result = "%s\n%s" % [result, "  ".join(tag_names)]
	return result

func _make_custom_tooltip(for_text: String) -> Object:
	if skill_id == "":
		return null
	var normalized_id := skill_id.strip_edges().to_lower()
	if normalized_id == "":
		return null
	var skill = SkillDataCsvLoader.load_skill(normalized_id)
	if skill == null:
		return null

	var root := PanelContainer.new()
	root.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	root.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.07, 0.09, 0.12, 0.96)
	panel_style.border_color = Color(0.29, 0.37, 0.46, 1.0)
	panel_style.border_width_left = 1
	panel_style.border_width_top = 1
	panel_style.border_width_right = 1
	panel_style.border_width_bottom = 1
	panel_style.set_corner_radius_all(6)
	root.add_theme_stylebox_override("panel", panel_style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_bottom", 7)
	root.add_child(margin)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	content.custom_minimum_size = Vector2(TOOLTIP_CONTENT_WIDTH, 0)
	margin.add_child(content)

	var title := Label.new()
	title.text = String(skill.get_display_name())
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(TOOLTIP_CONTENT_WIDTH, 0)
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	content.add_child(title)

	var tags := SkillDataCsvLoader.get_skill_tags(normalized_id)
	if not tags.is_empty():
		var tag_row := HFlowContainer.new()
		tag_row.add_theme_constant_override("h_separation", 4)
		tag_row.add_theme_constant_override("v_separation", 2)
		for raw_tag in tags:
			var tag_text := SkillDataCsvLoader.get_localized_tag_text(String(raw_tag))
			if tag_text == "":
				continue
			tag_row.add_child(_build_tag_chip(tag_text))
		if tag_row.get_child_count() > 0:
			content.add_child(tag_row)

	var desc := String(skill.get_display_description())
	if desc != "":
		var desc_label := Label.new()
		desc_label.text = desc
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.custom_minimum_size = Vector2(TOOLTIP_CONTENT_WIDTH, 0)
		desc_label.add_theme_font_size_override("font_size", 10)
		desc_label.add_theme_color_override("font_color", Color(0.82, 0.85, 0.89, 1.0))
		content.add_child(desc_label)

	root.reset_size()

	return root

func _build_tag_chip(tag_text: String) -> PanelContainer:
	var chip := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = TAG_CHIP_BG
	style.set_corner_radius_all(3)
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	chip.add_theme_stylebox_override("panel", style)

	var label := Label.new()
	label.text = tag_text
	label.add_theme_font_size_override("font_size", 9)
	label.add_theme_color_override("font_color", TAG_CHIP_TEXT)
	chip.add_child(label)
	return chip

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
