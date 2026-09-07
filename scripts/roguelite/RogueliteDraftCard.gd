extends PanelContainer

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

signal choice_selected(choice_id: String)

@onready var _category_label: Label = %CategoryLabel
@onready var _title_label: Label = %TitleLabel
@onready var _tag_row: HFlowContainer = %TagRow
@onready var _class_tag_label: Label = %ClassTagLabel
@onready var _desc_label: Label = %DescLabel
@onready var _pick_button: Button = %PickButton

var _choice_id: String = ""
var _effect_type: String = ""
var _target_unit_id: String = ""
var _skill_id: String = ""
var _target_class_id: String = ""
var _requires_skill_slot: bool = false
var _requires_passive_drop: bool = false
var _base_category_text: String = ""

func _ready() -> void:
	_pick_button.pressed.connect(func() -> void:
		if not _requires_skill_slot and not _requires_passive_drop:
			choice_selected.emit(_choice_id)
	)

func bind(choice: Dictionary) -> void:
	_choice_id = String(choice.get("id", ""))
	_effect_type = String(choice.get("effect_type", ""))
	_target_unit_id = String(choice.get("target_unit_id", "")).strip_edges().to_lower()
	_skill_id = String(choice.get("skill_id", "")).strip_edges().to_lower()
	_target_class_id = String(choice.get("target_class_id", "")).strip_edges().to_lower()
	_requires_skill_slot = bool(choice.get("requires_skill_slot", false))
	_requires_passive_drop = _effect_type == "grant_passive"
	_base_category_text = GameText.text("roguelite.draft.category.%s" % String(choice.get("category", "growth")), String(choice.get("category", "growth")).capitalize())
	_apply_card_palette(String(choice.get("category", "growth")))
	if String(choice.get("effect_status", "functional")) == "prototype":
		_base_category_text = "%s • %s" % [_base_category_text, GameText.text("roguelite.offer.prototype_tag", "Prototype")]
	_category_label.text = _base_category_text
	_title_label.text = String(choice.get("title", _choice_id))
	_build_tag_chips(choice.get("skill_tags", []))
	_desc_label.text = String(choice.get("description", ""))
	
	# Set class tag
	if _target_class_id != "":
		_class_tag_label.text = _target_class_id.capitalize()
	else:
		_class_tag_label.text = ""
	
	tooltip_text = ""
	
	if _requires_skill_slot:
		_pick_button.text = GameText.text("roguelite.draft.drag_to_slot", "Drag to a skill slot")
		_pick_button.disabled = true
	elif _requires_passive_drop:
		_pick_button.text = GameText.text("roguelite.draft.drag_to_passive", "Drag to passive area")
		_pick_button.disabled = true
	else:
		_pick_button.text = GameText.text("roguelite.draft.pick", "Take This")
		_pick_button.disabled = false

	_apply_locked_visual_state()

func _apply_card_palette(category: String) -> void:
	var accent := Color(0.3, 0.52, 0.8, 1.0)
	match category.strip_edges().to_lower():
		"class_passive":
			accent = Color(0.55, 0.38, 0.78, 1.0)
		"passive":
			accent = Color(0.2, 0.58, 0.56, 1.0)
		"growth":
			accent = Color(0.32, 0.62, 0.4, 1.0)
		"supply":
			accent = Color(0.75, 0.52, 0.2, 1.0)
		"relic":
			accent = Color(0.7, 0.48, 0.2, 1.0)
	_category_label.add_theme_color_override("font_color", accent.darkened(0.25))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.97, 1.0, 0.99)
	style.border_color = accent
	style.border_width_left = 2
	style.border_width_top = 4
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.set_corner_radius_all(12)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	style.shadow_size = 5
	add_theme_stylebox_override("panel", style)

func _build_tag_chips(tags: Array) -> void:
	for child in _tag_row.get_children():
		child.queue_free()
	for raw_tag in tags:
		var tag_text: String = SkillDataCsvLoader.get_localized_tag_text(String(raw_tag))
		if tag_text == "":
			continue
		var chip := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.18, 0.35, 0.58, 0.80)
		style.set_corner_radius_all(3)
		style.content_margin_left = 5.0
		style.content_margin_right = 5.0
		style.content_margin_top = 1.0
		style.content_margin_bottom = 1.0
		chip.add_theme_stylebox_override("panel", style)
		var lbl := Label.new()
		lbl.text = tag_text
		lbl.add_theme_font_size_override("font_size", 9)
		lbl.add_theme_color_override("font_color", Color(0.82, 0.91, 1.0, 1.0))
		chip.add_child(lbl)
		_tag_row.add_child(chip)

func _apply_locked_visual_state() -> void:
	var is_locked := RogueliteRun != null and int(RogueliteRun.get_draft_picks_remaining()) <= 0
	if is_locked:
		modulate = Color(1.0, 1.0, 1.0, 0.55)
		var locked_tag := GameText.text("roguelite.draft.locked_tag", "Selected")
		_category_label.text = "%s • %s" % [_base_category_text, locked_tag]
		_pick_button.text = GameText.text("roguelite.draft.locked_button", "Selected")
		_pick_button.disabled = true
	else:
		modulate = Color(1.0, 1.0, 1.0, 1.0)
		_category_label.text = _base_category_text

func _get_drag_data(_at_position: Vector2) -> Variant:
	if RogueliteRun != null and int(RogueliteRun.get_draft_picks_remaining()) <= 0:
		return null
	if not _requires_skill_slot and not _requires_passive_drop:
		return null

	var preview := PanelContainer.new()
	preview.custom_minimum_size = Vector2(180, 70)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 4)
	preview.add_child(content)

	var title := Label.new()
	title.text = _title_label.text
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 12)
	content.add_child(title)

	var hint := Label.new()
	if _requires_passive_drop:
		hint.text = GameText.text("roguelite.draft.drag_hint_passive", "Drop onto the passive panel")
	else:
		hint.text = GameText.text("roguelite.draft.drag_hint", "Drop onto a unit skill slot")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 10)
	content.add_child(hint)

	set_drag_preview(preview)
	return {
		"kind": "draft_choice_card",
		"choice_id": _choice_id,
		"effect_type": _effect_type,
		"target_unit_id": _target_unit_id,
		"skill_id": _skill_id,
	}
