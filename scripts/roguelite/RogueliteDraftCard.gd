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
	_pick_button.disabled = false

func set_selected(selected: bool) -> void:
	_pick_button.disabled = false
	_pick_button.text = "已選取 ✓ · 再點取消" if selected else "選擇此項"
	if selected:
		var style := get_theme_stylebox("panel").duplicate() as StyleBoxFlat
		style.border_color = Color(1.0, 0.73, 0.22)
		style.bg_color = Color(1.0, 0.94, 0.76)
		style.set_border_width_all(4)
		add_theme_stylebox_override("panel", style)

func _get_drag_data(_at_position: Vector2) -> Variant:
	return null
