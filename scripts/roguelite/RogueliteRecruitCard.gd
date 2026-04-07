extends PanelContainer

signal recruit_requested(unit_id: String)

@onready var _name_label: Label = %NameLabel
@onready var _class_label: Label = %ClassLabel
@onready var _background_label: Label = %BackgroundLabel
@onready var _skill_value_label: Label = %SkillValueLabel
@onready var _attr_value_label: Label = %AttrValueLabel
@onready var _equip_value_label: Label = %EquipValueLabel
@onready var _cost_label: Label = %CostLabel
@onready var _recruit_button: Button = %RecruitButton

var _unit_id: String = ""

func _ready() -> void:
	_recruit_button.pressed.connect(func() -> void:
		recruit_requested.emit(_unit_id)
	)

func bind(candidate: Dictionary, can_afford: bool, party_full: bool) -> void:
	_unit_id = String(candidate.get("unit_id", ""))
	_name_label.text = String(candidate.get("name", _unit_id))
	_class_label.text = String(candidate.get("class_name", ""))
	var skills: Array = candidate.get("skill_names", [])
	var attrs: Dictionary = candidate.get("attributes", {})
	var equips: Array = candidate.get("equipment_names", [])
	var background := String(candidate.get("background", candidate.get("description", "")))
	var skill_text := ", ".join(skills) if not skills.is_empty() else GameText.text("roguelite.town.no_skills", "Basic attack only")
	var equip_text := ", ".join(equips) if not equips.is_empty() else GameText.text("roguelite.town.recruit_equip_none", "No equipped gear")
	_background_label.text = background
	_skill_value_label.text = skill_text
	_attr_value_label.text = "STR %d  DEX %d  CON %d  INT %d  WIS %d  CHA %d" % [
		int(attrs.get("str", 0)), int(attrs.get("dex", 0)), int(attrs.get("con", 0)),
		int(attrs.get("int", 0)), int(attrs.get("wis", 0)), int(attrs.get("cha", 0)),
	]
	_equip_value_label.text = equip_text
	_cost_label.text = "%s: %d" % [GameText.text("roguelite.town.recruit_cost", "Cost"), int(candidate.get("cost", 0))]
	_recruit_button.text = GameText.text("roguelite.town.recruit_action", "Recruit")
	_recruit_button.disabled = (not can_afford) or party_full
