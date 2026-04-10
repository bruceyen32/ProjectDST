extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const PartyLoadoutOverlayScene = preload("res://scenes/ui/PartyLoadoutOverlay.tscn")
const RecruitCardScene = preload("res://scenes/roguelite/RogueliteRecruitCard.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _summary_label: Label = %SummaryLabel
@onready var _supplies_label: Label = %SuppliesLabel
@onready var _start_run_button: Button = %StartRunButton
@onready var _depart_button: Button = %DepartButton
@onready var _menu_button: Button = %MenuButton

@onready var _tavern_button: Button = %TavernButton
@onready var _church_button: Button = %ChurchButton
@onready var _shop_button: Button = %ShopButton

@onready var _tavern_section: Control = %TavernSection
@onready var _church_section: Control = %ChurchSection
@onready var _shop_section: Control = %ShopSection

@onready var _party_list: VBoxContainer = %PartyList
@onready var _recruit_list: VBoxContainer = %RecruitList
@onready var _empty_recruit_label: Label = %EmptyRecruitLabel
@onready var _party_title_label: Label = %PartyTitleLabel
@onready var _recruit_title_label: Label = %RecruitTitleLabel
@onready var _recruit_hint_label: Label = %RecruitHintLabel

@onready var _legacy_list: VBoxContainer = %LegacyList
@onready var _grave_list: VBoxContainer = %GraveList
@onready var _legacy_title_label: Label = %LegacyTitleLabel
@onready var _grave_title_label: Label = %GraveTitleLabel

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
	_church_button.pressed.connect(func() -> void: _switch_location("church"))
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
	_depart_button.disabled = (not RogueliteRun.is_run_active()) or (not RogueliteRun.can_depart_town())

	_tavern_button.text = GameText.text("roguelite.town.location.tavern", "Tavern")
	_church_button.text = GameText.text("roguelite.town.location.church", "Church")
	_shop_button.text = GameText.text("roguelite.town.location.shop", "Shop")

	_party_title_label.text = GameText.text("roguelite.town.party_title", "Current Party")
	_recruit_title_label.text = GameText.text("roguelite.town.recruit_title", "Town Recruit")
	_recruit_hint_label.text = GameText.text("roguelite.town.recruit_hint", "Fill vacant roles before departing the tower.")

	var cemetery_count: int = RogueliteRun.get_cemetery_count()
	var cemetery_cap: int = RogueliteRun.get_cemetery_capacity()
	_legacy_title_label.text = "%s  %d / %d" % [GameText.text("roguelite.town.cemetery_title", "Hero Cemetery"), cemetery_count, cemetery_cap]
	_grave_title_label.text = GameText.text("roguelite.town.pending_title", "Awaiting Burial")

	_shop_title_label.text = GameText.text("roguelite.town.shop_title", "Town Shop")
	_shop_desc_label.text = GameText.text("roguelite.town.shop_desc", "Open loadout to equip your party and rebalance before departure.")
	_loadout_button.text = GameText.text("roguelite.town.loadout", "Open Loadout")
	_loadout_button.disabled = not RogueliteRun.is_run_active()

	_populate_party()
	_populate_recruits()
	_populate_legacy()
	_populate_gravestones()
	_switch_location(_active_location)

func _switch_location(location_id: String) -> void:
	_active_location = location_id
	_tavern_section.visible = location_id == "tavern"
	_church_section.visible = location_id == "church"
	_shop_section.visible = location_id == "shop"
	_tavern_button.disabled = location_id == "tavern"
	_church_button.disabled = location_id == "church"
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
	var candidates: Array = RogueliteRun.get_recruit_candidates()
	_empty_recruit_label.visible = candidates.is_empty()
	_empty_recruit_label.text = GameText.text("roguelite.town.recruit_empty", "No more candidates are available in town right now.")
	var party_full: bool = RogueliteRun.get_party_unit_ids().size() >= RogueliteRun.get_max_party_size()
	var supplies: int = RogueliteRun.get_supplies()
	for candidate in candidates:
		var card = RecruitCardScene.instantiate()
		card.recruit_requested.connect(_on_recruit_requested)
		_recruit_list.add_child(card)
		card.bind(candidate, supplies >= int(candidate.get("cost", 0)), party_full)

func _populate_legacy() -> void:
	for child in _legacy_list.get_children():
		child.queue_free()
	var all_rows: Array = RogueliteRun.get_gravestone_rows()
	var cemetery_rows: Array = []
	for raw_row in all_rows:
		if typeof(raw_row) == TYPE_DICTIONARY and bool((raw_row as Dictionary).get("in_cemetery", false)):
			cemetery_rows.append(raw_row)
	if cemetery_rows.is_empty():
		var empty := Label.new()
		empty.text = GameText.text("roguelite.town.cemetery_empty", "No fallen heroes are interred here yet.")
		_legacy_list.add_child(empty)
		return
	for raw_row in cemetery_rows:
		var row: Dictionary = raw_row
		var panel := PanelContainer.new()
		_legacy_list.add_child(panel)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		panel.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		hbox.add_child(info)
		var name_label := Label.new()
		name_label.text = "%s  (%s)  |  %s %d" % [
			String(row.get("name", "")),
			String(row.get("class_id", "")),
			GameText.text("roguelite.town.summary_floor", "Floor"),
			int(row.get("floor", 0)),
		]
		name_label.add_theme_font_size_override("font_size", 13)
		info.add_child(name_label)
		var buff_label := Label.new()
		buff_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		buff_label.modulate = Color(0.78, 0.96, 0.84, 1.0)
		var buff_title := String(row.get("buff_title", ""))
		var buff_desc := String(row.get("buff_desc", ""))
		buff_label.text = "%s - %s" % [buff_title, buff_desc] if buff_title != "" else buff_desc
		info.add_child(buff_label)
		var dismiss_btn := Button.new()
		dismiss_btn.text = GameText.text("roguelite.town.cemetery_dismiss", "Remove")
		var grave_id := String(row.get("grave_id", ""))
		dismiss_btn.pressed.connect(_on_dismiss_gravestone.bind(grave_id))
		hbox.add_child(dismiss_btn)

func _populate_gravestones() -> void:
	for child in _grave_list.get_children():
		child.queue_free()
	var all_rows: Array = RogueliteRun.get_gravestone_rows()
	var pending_rows: Array = []
	for raw_row in all_rows:
		if typeof(raw_row) == TYPE_DICTIONARY and not bool((raw_row as Dictionary).get("in_cemetery", false)):
			pending_rows.append(raw_row)
	if pending_rows.is_empty():
		var empty := Label.new()
		empty.text = GameText.text("roguelite.town.pending_empty", "No heroes awaiting burial.")
		_grave_list.add_child(empty)
		return
	var can_place: bool = RogueliteRun.get_cemetery_count() < RogueliteRun.get_cemetery_capacity()
	for raw_row in pending_rows:
		var row: Dictionary = raw_row
		var panel := PanelContainer.new()
		_grave_list.add_child(panel)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		panel.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		hbox.add_child(info)
		var name_label := Label.new()
		name_label.text = "%s  (%s)  |  %s %d" % [
			String(row.get("name", "")),
			String(row.get("class_id", "")),
			GameText.text("roguelite.town.summary_floor", "Floor"),
			int(row.get("floor", 0)),
		]
		name_label.add_theme_font_size_override("font_size", 13)
		info.add_child(name_label)
		var buff_label := Label.new()
		buff_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		buff_label.modulate = Color(0.82, 0.88, 0.95, 1.0)
		var buff_title := String(row.get("buff_title", ""))
		var buff_desc := String(row.get("buff_desc", ""))
		buff_label.text = "%s - %s" % [buff_title, buff_desc] if buff_title != "" else buff_desc
		info.add_child(buff_label)
		if can_place:
			var place_btn := Button.new()
			place_btn.text = GameText.text("roguelite.town.cemetery_place", "Bury Here")
			var grave_id := String(row.get("grave_id", ""))
			place_btn.pressed.connect(_on_place_gravestone.bind(grave_id))
			hbox.add_child(place_btn)

func _on_recruit_requested(unit_id: String) -> void:
	var result: Dictionary = RogueliteRun.recruit_unit(unit_id)
	_summary_label.text = String(result.get("message", ""))
	_refresh()

func _on_start_next_run_pressed() -> void:
	RogueliteRun.start_next_run()
	_refresh()

func _on_depart_pressed() -> void:
	if not RogueliteRun.can_depart_town():
		_summary_label.text = GameText.text("roguelite.town.need_party", "At least two units are needed before departing.")
		return
	var error := get_tree().change_scene_to_file(TOWER_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [TOWER_SCENE, error])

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

func _on_dismiss_gravestone(grave_id: String) -> void:
	RogueliteRun.dismiss_gravestone(grave_id)
	_refresh()

func _on_place_gravestone(grave_id: String) -> void:
	var result: Dictionary = RogueliteRun.place_gravestone(grave_id)
	if not bool(result.get("ok", false)):
		_summary_label.text = String(result.get("message", ""))
	_refresh()

func _on_return_menu_pressed() -> void:
	RogueliteRun.abandon_to_menu()
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [MAIN_MENU_SCENE, error])
