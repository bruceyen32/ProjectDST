extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const MAGICAL_SPACE_SCENE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"
const PartyLoadoutOverlayScene = preload("res://scenes/ui/PartyLoadoutOverlay.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _summary_label: Label = %SummaryLabel
@onready var _supplies_label: Label = %SuppliesLabel
@onready var _start_run_button: Button = %StartRunButton
@onready var _depart_button: Button = %DepartButton
@onready var _menu_button: Button = %MenuButton

@onready var _tavern_button: Button = %TavernButton
@onready var _shop_button: Button = %ShopButton

@onready var _tavern_section: Control = %TavernSection
@onready var _shop_section: Control = %ShopSection

@onready var _party_list: VBoxContainer = %PartyList
@onready var _recruit_list: VBoxContainer = %RecruitList
@onready var _empty_recruit_label: Label = %EmptyRecruitLabel
@onready var _party_title_label: Label = %PartyTitleLabel
@onready var _recruit_title_label: Label = %RecruitTitleLabel
@onready var _recruit_hint_label: Label = %RecruitHintLabel

@onready var _shop_title_label: Label = %ShopTitleLabel
@onready var _shop_desc_label: Label = %ShopDescLabel
@onready var _loadout_button: Button = %LoadoutButton

var _active_loadout_overlay = null
var _active_location: String = "tavern"
var _relic_test_button: Button = null

func _ready() -> void:
	RogueliteRun.ensure_town_session()
	_start_run_button.pressed.connect(_on_start_next_run_pressed)
	_depart_button.pressed.connect(_on_depart_pressed)
	_loadout_button.pressed.connect(_on_open_loadout_pressed)
	_menu_button.pressed.connect(_on_return_menu_pressed)
	_tavern_button.pressed.connect(func() -> void: _switch_location("tavern"))
	_shop_button.pressed.connect(func() -> void: _switch_location("shop"))
	_ensure_relic_test_button()
	_refresh()

func _refresh() -> void:
	_title_label.text = RogueliteRun.get_mode_title()
	_menu_button.text = GameText.text("roguelite.common.return_menu", "Return to Menu")
	_start_run_button.text = GameText.text("roguelite.town.start_next_run", "Start Next Expedition") if RogueliteRun.is_run_over() else GameText.text("roguelite.town.start_run", "Refresh Expedition")
	_depart_button.text = GameText.text("roguelite.town.depart", "Depart for the Tower")
	_supplies_label.text = "%s: %d" % [GameText.text("roguelite.town.supplies", "Supplies"), RogueliteRun.get_supplies()]
	_summary_label.text = _build_summary_text()
	# 魔法空間才是起始技能選擇與最終出發點；此處只需確認主角團到齊。
	_depart_button.disabled = (not RogueliteRun.is_run_active()) or (RogueliteRun.get_party_unit_ids().size() < RogueliteRun.get_max_party_size())

	_tavern_button.text = GameText.text("roguelite.town.location.tavern", "Tavern")
	_shop_button.text = GameText.text("roguelite.town.location.shop", "Shop")

	_party_title_label.text = GameText.text("roguelite.town.party_title", "Current Party")
	_recruit_title_label.text = GameText.text("roguelite.town.protagonist_title", "Fixed Protagonist Squad")
	_recruit_hint_label.text = GameText.text("roguelite.town.protagonist_hint", "After a wipe, the four heroes reroll classes, stats, and equipment.")

	_shop_title_label.text = GameText.text("roguelite.town.shop_title", "Town Shop")
	_shop_desc_label.text = GameText.text("roguelite.town.shop_desc", "Open loadout to equip your party and rebalance before departure.")
	_loadout_button.text = GameText.text("roguelite.town.loadout", "Open Loadout")
	_loadout_button.disabled = not RogueliteRun.is_run_active()

	_populate_party()
	_populate_recruits()
	_switch_location(_active_location)

func _switch_location(location_id: String) -> void:
	if location_id != "shop":
		location_id = "tavern"
	_active_location = location_id
	_tavern_section.visible = location_id == "tavern"
	_shop_section.visible = location_id == "shop"
	_tavern_button.disabled = location_id == "tavern"
	_shop_button.disabled = location_id == "shop"

func _build_summary_text() -> String:
	var summary: Dictionary = RogueliteRun.get_recent_summary()
	if summary.is_empty():
		return GameText.text("roguelite.town.summary_idle", "Draft your lineup, check the shared bag, and head out when ready.")
	var victory_text := GameText.text("roguelite.town.summary_victory", "Run cleared") if bool(summary.get("victory", false)) else GameText.text("roguelite.town.summary_defeat", "Run failed")
	var casualties: Array = summary.get("casualties", [])
	return "%s | %s: %d | %s: %d" % [
		victory_text,
		GameText.text("roguelite.town.summary_floor", "Floors"),
		int(summary.get("cleared_floors", 0)),
		GameText.text("roguelite.town.summary_casualties", "Casualties"),
		casualties.size(),
	]

func _populate_party() -> void:
	for child in _party_list.get_children():
		child.queue_free()
	for row in RogueliteRun.get_party_summary_rows():
		var unit_id := String(row.get("unit_id", "")).strip_edges().to_lower()
		var panel := PanelContainer.new()
		_party_list.add_child(panel)
		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 4)
		panel.add_child(content)
		var title := Label.new()
		title.text = "%s  |  %s" % [String(row.get("name", "")), String(row.get("class_name", ""))]
		title.add_theme_font_size_override("font_size", 14)
		content.add_child(title)
		var stats: Dictionary = row.get("stats", {})
		var stat_label := Label.new()
		stat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stat_label.text = "HP %d  ATK %d  DEF %d  MOVE %d  SPD %d" % [
			int(stats.get("hp", 0)),
			int(stats.get("atk", 0)),
			int(stats.get("def", 0)),
			int(stats.get("move", 0)),
			int(stats.get("spd", 0)),
		]
		content.add_child(stat_label)
		var skills: Array = row.get("skills", [])
		var skill_label := Label.new()
		skill_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		skill_label.modulate = Color(0.82, 0.88, 0.95, 1.0)
		skill_label.text = "%s: %s" % [
			GameText.text("roguelite.town.skills", "Skills"),
			", ".join(skills) if not skills.is_empty() else GameText.text("roguelite.town.no_skills", "Basic attack only"),
		]
		content.add_child(skill_label)

		var equipped_relic_ids: Array = RogueliteRun.get_unit_relic_ids(unit_id)
		var equipped_relic_names: PackedStringArray = []
		for raw_relic in equipped_relic_ids:
			equipped_relic_names.append(RogueliteRun.get_relic_display_name(String(raw_relic)))

		var relic_label := Label.new()
		relic_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		relic_label.modulate = Color(0.98, 0.9, 0.68, 1.0)
		relic_label.text = "%s (%d/3): %s" % [
			GameText.text("roguelite.town.relics", "Relics"),
			equipped_relic_ids.size(),
			", ".join(equipped_relic_names) if not equipped_relic_names.is_empty() else GameText.text("roguelite.town.relic_none", "None"),
		]
		content.add_child(relic_label)

		var equip_row := HBoxContainer.new()
		equip_row.add_theme_constant_override("separation", 6)
		content.add_child(equip_row)

		var relic_picker := OptionButton.new()
		relic_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		relic_picker.add_item(GameText.text("roguelite.town.relic_pick", "Pick backpack relic"))
		var relic_rows: Array = RogueliteRun.get_relic_backpack_rows()
		for relic in relic_rows:
			var row_data: Dictionary = relic
			var relic_title := String(row_data.get("title", String(row_data.get("relic_id", ""))))
			var relic_id := String(row_data.get("relic_id", ""))
			relic_picker.add_item(relic_title)
			relic_picker.set_item_metadata(relic_picker.item_count - 1, relic_id)
		equip_row.add_child(relic_picker)

		var equip_btn := Button.new()
		equip_btn.text = GameText.text("roguelite.town.relic_equip", "Equip")
		equip_btn.disabled = relic_picker.item_count <= 1
		equip_btn.pressed.connect(_on_equip_relic_requested.bind(unit_id, relic_picker))
		equip_row.add_child(equip_btn)

		if not equipped_relic_ids.is_empty():
			var unequip_row := HBoxContainer.new()
			unequip_row.add_theme_constant_override("separation", 6)
			content.add_child(unequip_row)
			for raw_relic in equipped_relic_ids:
				var relic_id := String(raw_relic)
				var btn := Button.new()
				btn.text = "%s %s" % [GameText.text("roguelite.town.relic_unequip", "Unequip"), RogueliteRun.get_relic_display_name(relic_id)]
				btn.pressed.connect(_on_unequip_relic_requested.bind(unit_id, relic_id))
				unequip_row.add_child(btn)

func _on_equip_relic_requested(unit_id: String, relic_picker: OptionButton) -> void:
	if relic_picker == null or relic_picker.selected <= 0:
		return
	var relic_id := String(relic_picker.get_item_metadata(relic_picker.selected)).strip_edges().to_lower()
	if relic_id == "":
		return
	var result: Dictionary = RogueliteRun.equip_relic_to_unit(unit_id, relic_id)
	_summary_label.text = String(result.get("message", ""))
	_refresh()

func _on_unequip_relic_requested(unit_id: String, relic_id: String) -> void:
	var result: Dictionary = RogueliteRun.unequip_relic_from_unit(unit_id, relic_id)
	_summary_label.text = String(result.get("message", ""))
	_refresh()

func _populate_recruits() -> void:
	for child in _recruit_list.get_children():
		child.queue_free()
	_empty_recruit_label.visible = true
	_empty_recruit_label.text = GameText.text("roguelite.town.recruit_locked", "The protagonist squad is fixed this run.")

func _on_start_next_run_pressed() -> void:
	RogueliteRun.start_next_run()
	_refresh()

func _on_depart_pressed() -> void:
	if RogueliteRun.get_party_unit_ids().size() < RogueliteRun.get_max_party_size():
		_summary_label.text = GameText.text("roguelite.town.need_full_party", "All four protagonists must be ready before departing.")
		return
	var error := get_tree().change_scene_to_file(MAGICAL_SPACE_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [MAGICAL_SPACE_SCENE, error])

func _on_open_loadout_pressed() -> void:
	if _active_loadout_overlay != null and is_instance_valid(_active_loadout_overlay):
		return
	_active_loadout_overlay = PartyLoadoutOverlayScene.instantiate()
	add_child(_active_loadout_overlay)
	_active_loadout_overlay.open_with_party(RogueliteRun.get_party_unit_data())
	_active_loadout_overlay.closed.connect(func() -> void:
		_active_loadout_overlay = null
	)

func _ensure_relic_test_button() -> void:
	if _relic_test_button != null and is_instance_valid(_relic_test_button):
		return
	_relic_test_button = Button.new()
	_relic_test_button.text = GameText.text("roguelite.town.relic_test_pack", "Test: Fill Relic Pack")
	_relic_test_button.pressed.connect(_on_relic_test_pack_pressed)
	_shop_section.add_child(_relic_test_button)

func _on_relic_test_pack_pressed() -> void:
	var result: Dictionary = RogueliteRun.grant_missing_relics_for_testing()
	_summary_label.text = String(result.get("message", ""))
	_refresh()

func _on_return_menu_pressed() -> void:
	RogueliteRun.abandon_to_menu()
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [MAIN_MENU_SCENE, error])
