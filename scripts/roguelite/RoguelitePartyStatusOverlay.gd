extends CanvasLayer
class_name RoguelitePartyStatusOverlay

signal closed

@onready var _panel: PanelContainer = $OverlayPanel
@onready var _title_label: Label = $OverlayPanel/PanelMargin/RootVBox/Header/TitleLabel
@onready var _close_button: Button = $OverlayPanel/PanelMargin/RootVBox/Header/CloseButton
@onready var _party_list: VBoxContainer = $OverlayPanel/PanelMargin/RootVBox/BodyRow/PartyPanel/PartyMargin/PartyScroll/PartyList
@onready var _backpack_title: Label = $OverlayPanel/PanelMargin/RootVBox/BodyRow/BackpackPanel/BackpackMargin/BackpackVBox/BackpackTitle
@onready var _backpack_list: VBoxContainer = $OverlayPanel/PanelMargin/RootVBox/BodyRow/BackpackPanel/BackpackMargin/BackpackVBox/BackpackScroll/BackpackList
@onready var _status_label: Label = $OverlayPanel/PanelMargin/RootVBox/StatusLabel

var _roguelite_run: Node = null

func _ready() -> void:
	if _close_button == null:
		push_error("RoguelitePartyStatusOverlay: CloseButton node not found.")
		return
	_close_button.pressed.connect(_on_close_pressed)
	if _panel != null:
		_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
		var tween := create_tween()
		tween.tween_property(_panel, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.18)

func open_with_run(roguelite_run: Node) -> void:
	_roguelite_run = roguelite_run
	_refresh()

func _refresh() -> void:
	if _roguelite_run == null:
		return

	_title_label.text = GameText.text("roguelite.tower.party_status_title", "Expedition Party Status")
	_close_button.text = GameText.text("roguelite.common.close", "Close")
	_backpack_title.text = GameText.text("roguelite.tower.relic_backpack", "Relic Backpack")

	for child in _party_list.get_children():
		child.queue_free()
	for child in _backpack_list.get_children():
		child.queue_free()

	var backpack_rows: Array = _roguelite_run.get_relic_backpack_rows()
	for row in _roguelite_run.get_party_summary_rows():
		if typeof(row) != TYPE_DICTIONARY:
			continue
		_add_party_card(row as Dictionary, backpack_rows)

	if backpack_rows.is_empty():
		var empty := Label.new()
		empty.text = GameText.text("roguelite.tower.relic_backpack_empty", "No relics in backpack.")
		empty.modulate = Color(0.78, 0.78, 0.72, 1.0)
		_backpack_list.add_child(empty)
	else:
		for raw in backpack_rows:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var relic: Dictionary = raw
			var row := VBoxContainer.new()
			row.add_theme_constant_override("separation", 2)
			_backpack_list.add_child(row)
			var relic_name_label := Label.new()
			relic_name_label.text = String(relic.get("title", String(relic.get("relic_id", ""))))
			relic_name_label.add_theme_font_size_override("font_size", 14)
			relic_name_label.modulate = Color(0.94, 0.86, 0.62, 1.0)
			row.add_child(relic_name_label)
			var desc := Label.new()
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.text = String(relic.get("description", ""))
			desc.modulate = Color(0.84, 0.84, 0.8, 1.0)
			row.add_child(desc)

func _add_party_card(row: Dictionary, backpack_rows: Array) -> void:
	var unit_id := String(row.get("unit_id", "")).strip_edges().to_lower()
	if unit_id == "":
		return

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_party_list.add_child(panel)

	var card_vbox := VBoxContainer.new()
	card_vbox.add_theme_constant_override("separation", 6)
	panel.add_child(card_vbox)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	card_vbox.add_child(top)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text = "%s  |  %s" % [String(row.get("name", "")), String(row.get("class_name", ""))]
	title.add_theme_font_size_override("font_size", 16)
	top.add_child(title)

	var stats: Dictionary = row.get("stats", {})
	var stats_label := Label.new()
	stats_label.text = "HP %d  ATK %d  DEF %d  MOVE %d  SPD %d" % [
		int(stats.get("hp", 0)),
		int(stats.get("atk", 0)),
		int(stats.get("def", 0)),
		int(stats.get("move", 0)),
		int(stats.get("spd", 0)),
	]
	stats_label.modulate = Color(0.74, 0.84, 0.94, 1.0)
	card_vbox.add_child(stats_label)

	var skills: Array = row.get("skills", [])
	var skill_label := Label.new()
	skill_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skill_label.text = "%s: %s" % [
		GameText.text("roguelite.town.skills", "Skills"),
		", ".join(skills) if not skills.is_empty() else GameText.text("roguelite.town.no_skills", "Basic attack only"),
	]
	skill_label.modulate = Color(0.88, 0.9, 0.94, 1.0)
	card_vbox.add_child(skill_label)

	var equipped_ids: Array = _roguelite_run.get_unit_relic_ids(unit_id)
	var equipped_names: PackedStringArray = []
	for raw_id in equipped_ids:
		equipped_names.append(_roguelite_run.get_relic_display_name(String(raw_id)))

	var relics_label := Label.new()
	relics_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relics_label.text = "%s (%d/3): %s" % [
		GameText.text("roguelite.town.relics", "Relics"),
		equipped_ids.size(),
		", ".join(equipped_names) if not equipped_names.is_empty() else GameText.text("roguelite.town.relic_none", "None"),
	]
	relics_label.modulate = Color(0.98, 0.87, 0.63, 1.0)
	card_vbox.add_child(relics_label)

	var equip_row := HBoxContainer.new()
	equip_row.add_theme_constant_override("separation", 6)
	card_vbox.add_child(equip_row)

	var picker := OptionButton.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.add_item(GameText.text("roguelite.town.relic_pick", "Pick backpack relic"))
	for raw_relic in backpack_rows:
		if typeof(raw_relic) != TYPE_DICTIONARY:
			continue
		var relic_row: Dictionary = raw_relic
		picker.add_item(String(relic_row.get("title", String(relic_row.get("relic_id", "")))) )
		picker.set_item_metadata(picker.item_count - 1, String(relic_row.get("relic_id", "")))
	equip_row.add_child(picker)

	var equip_btn := Button.new()
	equip_btn.text = GameText.text("roguelite.town.relic_equip", "Equip")
	equip_btn.disabled = picker.item_count <= 1
	equip_btn.pressed.connect(_on_equip_pressed.bind(unit_id, picker))
	equip_row.add_child(equip_btn)

	if not equipped_ids.is_empty():
		var unequip_row := HBoxContainer.new()
		unequip_row.add_theme_constant_override("separation", 6)
		card_vbox.add_child(unequip_row)
		for raw_id in equipped_ids:
			var relic_id := String(raw_id).strip_edges().to_lower()
			var btn := Button.new()
			btn.text = "%s %s" % [GameText.text("roguelite.town.relic_unequip", "Unequip"), _roguelite_run.get_relic_display_name(relic_id)]
			btn.pressed.connect(_on_unequip_pressed.bind(unit_id, relic_id))
			unequip_row.add_child(btn)

func _on_equip_pressed(unit_id: String, picker: OptionButton) -> void:
	if _roguelite_run == null or picker == null or picker.selected <= 0:
		return
	var relic_id := String(picker.get_item_metadata(picker.selected)).strip_edges().to_lower()
	if relic_id == "":
		return
	var result: Dictionary = _roguelite_run.equip_relic_to_unit(unit_id, relic_id)
	_status_label.text = String(result.get("message", ""))
	_refresh()

func _on_unequip_pressed(unit_id: String, relic_id: String) -> void:
	if _roguelite_run == null:
		return
	var result: Dictionary = _roguelite_run.unequip_relic_from_unit(unit_id, relic_id)
	_status_label.text = String(result.get("message", ""))
	_refresh()

func _on_close_pressed() -> void:
	closed.emit()
	queue_free()
