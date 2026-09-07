extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const DraftCardScene = preload("res://scenes/roguelite/RogueliteDraftCard.tscn")
const DraftSkillDropSlotScene = preload("res://scenes/roguelite/DraftSkillDropSlot.tscn")

const UNIT_PANEL_BG := Color(0.94, 0.96, 0.99, 0.98)
const UNIT_PANEL_BORDER := Color(0.7, 0.77, 0.86, 1.0)
const PASSIVE_PANEL_BG := Color(0.93, 0.95, 0.98, 0.98)
const PASSIVE_PANEL_BORDER := Color(0.68, 0.74, 0.84, 1.0)

@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _choice_row: HBoxContainer = %ChoiceRow
@onready var _party_title_label: Label = %PartyTitleLabel
@onready var _party_skill_row: HBoxContainer = %PartySkillRow
@onready var _passive_title_label: Label = %PassiveTitleLabel
@onready var _passive_section: PanelContainer = %PassiveSection
@onready var _passive_list: HFlowContainer = %PassiveList
@onready var _status_label: Label = %StatusLabel
@onready var _abandon_button: Button = %AbandonButton
@onready var _confirm_button: Button = %ConfirmButton
@onready var _reselect_button: Button = %ReselectButton
@onready var _overwrite_dialog: ConfirmationDialog = %OverwriteDialog

var _pending_overwrite_request := {
	"choice_id": "",
	"unit_id": "",
	"slot_index": -1,
}
var _awaiting_confirm: bool = false
var _draft_snapshot: Dictionary = {}
var _initial_picks_remaining: int = 0

func _ready() -> void:
	var offer_context: Dictionary = RogueliteRun.get_pending_offer_context() if RogueliteRun != null and RogueliteRun.has_method("get_pending_offer_context") else {}
	var source := String(offer_context.get("source", "battle"))
	var source_key: String = "roguelite.offer.source.%s" % source
	var source_name: String = GameText.text(source_key, GameText.text("roguelite.offer.source.battle", "Battle Loot"))
	_title_label.text = GameText.text("roguelite.offer.title", "Act {act} · {source}").format({"act": int(offer_context.get("act_index", 1)), "source": source_name})
	if source == "event" and String(offer_context.get("event_kind", "")) == "embers":
		_title_label.text = GameText.text("roguelite.event.embers.title", "Whispers in the Embers")
	elif source == "event":
		_title_label.text = GameText.text("roguelite.event.wayfarer.title", "A Wayfarer's Find")
	_party_title_label.text = GameText.text("roguelite.offer.build_summary", "Party Build (● = run mutation)")
	_passive_title_label.text = GameText.text("roguelite.offer.team_passives", "Team Passives")
	_overwrite_dialog.title = GameText.text("roguelite.draft.overwrite_title", "Replace Skill?")
	_overwrite_dialog.ok_button_text = GameText.text("common.yes", "Yes")
	_abandon_button.text = GameText.text("roguelite.draft.abandon", "Abandon")
	_confirm_button.text = GameText.text("roguelite.draft.confirm", "Confirm")
	_reselect_button.text = GameText.text("roguelite.draft.reselect", "Reselect")
	_abandon_button.pressed.connect(_on_abandon_pressed)
	_confirm_button.pressed.connect(_on_confirm_pressed)
	_reselect_button.pressed.connect(_on_reselect_pressed)
	var cancel_btn := _overwrite_dialog.get_cancel_button()
	if cancel_btn != null:
		cancel_btn.text = GameText.text("common.no", "No")
	_overwrite_dialog.confirmed.connect(_on_overwrite_confirmed)
	_overwrite_dialog.canceled.connect(_on_overwrite_canceled)
	if _passive_section != null and _passive_section.has_signal("passive_choice_dropped"):
		_passive_section.connect("passive_choice_dropped", Callable(self, "_on_passive_choice_dropped"))
	_draft_snapshot = RogueliteRun.get_draft_selection_snapshot()
	_initial_picks_remaining = RogueliteRun.get_draft_picks_remaining()
	_refresh()

func _refresh() -> void:
	if not _awaiting_confirm:
		_status_label.text = ""
	for child in _choice_row.get_children():
		child.queue_free()
	var picks_remaining: int = RogueliteRun.get_draft_picks_remaining()
	_subtitle_label.text = GameText.text("roguelite.offer.subtitle", "Choose one of three rewards: invest in your build or preserve resources for the road ahead.")
	var context: Dictionary = RogueliteRun.get_pending_offer_context()
	if String(context.get("source", "")) == "event" and String(context.get("event_kind", "")) == "embers":
		_subtitle_label.text = GameText.text("roguelite.event.embers.prompt", "The embers offer either momentum now or knowledge for the road ahead.")
	elif String(context.get("source", "")) == "event":
		_subtitle_label.text = GameText.text("roguelite.event.wayfarer.prompt", "Choose a practical advantage for the road ahead.")
	elif String(context.get("source", "")) == "elite" and RogueliteRun.get_selected_passive_ids().size() >= RogueliteRun.get_team_passive_slot_count():
		_subtitle_label.text = GameText.text("roguelite.offer.elite_replace_prompt", "Team passive slots are full. Click a current passive to remove it before choosing a replacement.")
	for choice in RogueliteRun.get_draft_choices():
		var card = DraftCardScene.instantiate()
		card.choice_selected.connect(_on_choice_selected)
		_choice_row.add_child(card)
		card.bind(choice)
	_refresh_party_skill_row()
	_refresh_passive_list()
	_update_action_buttons()
	if _choice_row.get_child_count() == 0 and not _awaiting_confirm:
		_status_label.text = GameText.text("roguelite.draft.empty", "No draft choices are waiting.")

func _refresh_party_skill_row() -> void:
	for child in _party_skill_row.get_children():
		child.queue_free()

	var summary_by_unit_id: Dictionary = {}
	for raw_summary in RogueliteRun.get_party_summary_rows():
		if typeof(raw_summary) != TYPE_DICTIONARY:
			continue
		var summary: Dictionary = raw_summary
		summary_by_unit_id[String(summary.get("unit_id", "")).strip_edges().to_lower()] = summary

	for row in RogueliteRun.get_draft_party_skill_rows():
		var unit_id := String(row.get("unit_id", ""))
		var summary: Dictionary = summary_by_unit_id.get(unit_id.strip_edges().to_lower(), {})
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(0, 0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", _build_panel_style(UNIT_PANEL_BG, UNIT_PANEL_BORDER, 6))
		_party_skill_row.add_child(card)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_bottom", 6)
		card.add_child(margin)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 5)
		margin.add_child(content)

		var name_label := Label.new()
		name_label.text = "%s　%s" % [String(row.get("name", unit_id)), String(summary.get("class_name", ""))]
		name_label.add_theme_font_size_override("font_size", 15)
		name_label.add_theme_color_override("font_color", Color(0.1, 0.15, 0.21, 1.0))
		content.add_child(name_label)

		_add_unit_status_line(content, summary)

		var slots_grid := GridContainer.new()
		slots_grid.columns = 4
		slots_grid.add_theme_constant_override("h_separation", 5)
		slots_grid.add_theme_constant_override("v_separation", 4)
		content.add_child(slots_grid)

		for slot in row.get("skill_slots", []):
			if typeof(slot) != TYPE_DICTIONARY:
				continue
			var slot_data: Dictionary = slot
			var slot_node = DraftSkillDropSlotScene.instantiate()
			slot_node.draft_choice_dropped.connect(_on_skill_slot_dropped)
			slot_node.setup(
				unit_id,
				int(slot_data.get("slot_index", 0)),
				String(slot_data.get("skill_id", "")),
				String(slot_data.get("skill_name", "")),
				String(slot_data.get("class_id", ""))
			)
			slots_grid.add_child(slot_node)

		_add_unit_build_details(content, row)

func _add_unit_status_line(content: VBoxContainer, summary: Dictionary) -> void:
	var stats: Dictionary = summary.get("stats", {})
	if stats.is_empty():
		return
	var current_hp := int(stats.get("hp", 0))
	var max_hp := maxi(1, int(stats.get("max_hp", current_hp)))
	var status_label := Label.new()
	status_label.text = GameText.text(
		"roguelite.draft.party_unit_summary",
		"HP {hp}/{max_hp}  ATK {atk}  DEF {defense}  MOVE {move}  SPD {speed}"
	).format({
		"hp": current_hp,
		"max_hp": max_hp,
		"atk": int(stats.get("atk", 0)),
		"defense": int(stats.get("def", 0)),
		"move": int(stats.get("move", 0)),
		"speed": int(stats.get("spd", 0)),
	})
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override(
		"font_color",
		Color(0.68, 0.12, 0.12, 1.0) if current_hp <= max_hp / 3 else Color(0.18, 0.32, 0.43, 1.0)
	)
	content.add_child(status_label)

func _add_unit_build_details(content: VBoxContainer, row: Dictionary) -> void:
	var mutation_lines: Array[String] = []
	for raw_slot in row.get("skill_slots", []):
		if typeof(raw_slot) != TYPE_DICTIONARY:
			continue
		var slot: Dictionary = raw_slot
		var branch_names: Array[String] = []
		for raw_mutation in slot.get("mutation_rows", []):
			if typeof(raw_mutation) == TYPE_DICTIONARY:
				branch_names.append(String((raw_mutation as Dictionary).get("title", "")))
		if not branch_names.is_empty():
			mutation_lines.append("%s  →  %s" % [String(slot.get("skill_name", "")), ", ".join(branch_names)])
	if not mutation_lines.is_empty():
		var branch_label := Label.new()
		branch_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		branch_label.text = "%s\n%s" % [
			GameText.text("roguelite.build.branches", "Skill Branches"),
			"\n".join(mutation_lines),
		]
		branch_label.add_theme_font_size_override("font_size", 11)
		branch_label.add_theme_color_override("font_color", Color(0.36, 0.3, 0.7, 1.0))
		content.add_child(branch_label)

	var class_passives: Array = row.get("class_passives", [])
	if not class_passives.is_empty():
		var passive_header := Label.new()
		passive_header.text = "%s  %d/%d" % [
			GameText.text("roguelite.build.class_passives", "Class Passives"),
			class_passives.size(),
			6,
		]
		passive_header.add_theme_font_size_override("font_size", 11)
		passive_header.add_theme_color_override("font_color", Color(0.2, 0.38, 0.55, 1.0))
		content.add_child(passive_header)
		var passive_chips := HFlowContainer.new()
		passive_chips.add_theme_constant_override("h_separation", 4)
		passive_chips.add_theme_constant_override("v_separation", 2)
		content.add_child(passive_chips)
		for raw_passive in class_passives:
			if typeof(raw_passive) != TYPE_DICTIONARY:
				continue
			var passive: Dictionary = raw_passive
			var chip := Label.new()
			chip.text = "◆ " + String(passive.get("title", ""))
			chip.tooltip_text = String(passive.get("description", ""))
			chip.add_theme_font_size_override("font_size", 11)
			chip.add_theme_color_override("font_color", Color(0.18, 0.33, 0.47, 1.0))
			passive_chips.add_child(chip)

func _refresh_passive_list() -> void:
	for child in _passive_list.get_children():
		child.queue_free()

	var passives: Array = RogueliteRun.get_selected_passive_rows()
	if passives.is_empty():
		var empty := Label.new()
		empty.text = GameText.text("roguelite.draft.passive_none", "No passive selected yet.")
		empty.modulate = Color(0.65, 0.68, 0.72, 1.0)
		empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_passive_list.add_child(empty)
		return

	for raw_row in passives:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		var card := Button.new()
		card.custom_minimum_size = Vector2(180, 0)
		var removable := bool(row.get("removable", true))
		card.tooltip_text = String(row.get("description", ""))
		if removable:
			card.tooltip_text += "\n\n" + GameText.text("roguelite.draft.passive_remove_hint", "Click to remove and free this passive slot.")
		card.flat = false
		card.focus_mode = Control.FOCUS_NONE
		card.add_theme_stylebox_override("normal", _build_panel_style(PASSIVE_PANEL_BG, PASSIVE_PANEL_BORDER, 6))
		card.add_theme_stylebox_override("hover", _build_panel_style(Color(0.98, 0.99, 1.0, 1.0), Color(0.44, 0.58, 0.78, 1.0), 6))
		card.add_theme_stylebox_override("pressed", _build_panel_style(Color(0.84, 0.89, 0.96, 1.0), Color(0.35, 0.5, 0.72, 1.0), 6))
		if not removable:
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if removable:
			card.pressed.connect(_on_passive_remove_requested.bind(String(row.get("id", ""))))
		_passive_list.add_child(card)

		var margin := MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 6)
		margin.add_theme_constant_override("margin_top", 5)
		margin.add_theme_constant_override("margin_right", 6)
		margin.add_theme_constant_override("margin_bottom", 5)
		card.add_child(margin)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 2)
		margin.add_child(content)

		var label := Label.new()
		label.text = "%s  ×" % String(row.get("title", String(row.get("id", "")))) if removable else String(row.get("title", String(row.get("id", ""))))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(0.06, 0.09, 0.14, 1.0))
		content.add_child(label)

		var description := String(row.get("description", "")).strip_edges()
		if description != "":
			var desc_label := Label.new()
			desc_label.text = description
			desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc_label.add_theme_font_size_override("font_size", 10)
			desc_label.add_theme_color_override("font_color", Color(0.2, 0.27, 0.36, 1.0))
			content.add_child(desc_label)

func _on_passive_remove_requested(passive_id: String) -> void:
	if RogueliteRun == null or not RogueliteRun.has_method("remove_team_passive"):
		return
	if RogueliteRun.remove_team_passive(passive_id):
		_status_label.text = GameText.text("roguelite.offer.passive_removed", "Passive removed. Choose a new one to replace it.")
		_refresh_passive_list()

func _build_panel_style(bg_color: Color, border_color: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(radius)
	return style

func _on_choice_selected(choice_id: String) -> void:
	var result: Dictionary = RogueliteRun.apply_draft_choice(choice_id)
	_handle_apply_result(result)

func _on_skill_slot_dropped(unit_id: String, slot_index: int, payload: Dictionary) -> void:
	if _awaiting_confirm:
		_status_label.text = GameText.text("roguelite.draft.selection_locked", "You have already selected all picks. Press Confirm or Reselect.")
		return
	var choice_id := String(payload.get("choice_id", "")).strip_edges()
	if choice_id == "":
		_status_label.text = GameText.text("roguelite.draft.invalid", "Draft option is no longer available.")
		return
	var result: Dictionary = RogueliteRun.apply_draft_choice_to_skill_slot(choice_id, unit_id, slot_index)
	if bool(result.get("requires_overwrite_confirm", false)):
		_pending_overwrite_request["choice_id"] = choice_id
		_pending_overwrite_request["unit_id"] = unit_id
		_pending_overwrite_request["slot_index"] = slot_index
		var existing_name := String(result.get("existing_skill_name", ""))
		var incoming_name := String(result.get("incoming_skill_name", ""))
		_overwrite_dialog.dialog_text = GameText.text(
			"roguelite.draft.overwrite_prompt",
			"Replace {existing} with {incoming}?"
		).format({
			"existing": existing_name,
			"incoming": incoming_name,
		})
		_overwrite_dialog.popup_centered()
		return
	_handle_apply_result(result)

func _on_passive_choice_dropped(payload: Dictionary) -> void:
	if int(RogueliteRun.get_draft_picks_remaining()) <= 0:
		_status_label.text = GameText.text("roguelite.draft.selection_locked", "You have already selected all picks. Press Confirm or Reselect.")
		return
	if String(payload.get("effect_type", "")) != "grant_passive":
		_status_label.text = GameText.text("roguelite.draft.passive_drop_only", "Only passive cards can be dropped here.")
		return
	var choice_id := String(payload.get("choice_id", "")).strip_edges()
	if choice_id == "":
		_status_label.text = GameText.text("roguelite.draft.invalid", "Draft option is no longer available.")
		return
	var result: Dictionary = RogueliteRun.apply_draft_choice(choice_id)
	_handle_apply_result(result)

func _on_overwrite_confirmed() -> void:
	var choice_id := String(_pending_overwrite_request.get("choice_id", "")).strip_edges()
	var unit_id := String(_pending_overwrite_request.get("unit_id", "")).strip_edges().to_lower()
	var slot_index := int(_pending_overwrite_request.get("slot_index", -1))
	_clear_pending_overwrite()
	if choice_id == "" or unit_id == "" or slot_index < 0:
		return
	var result: Dictionary = RogueliteRun.apply_draft_choice_to_skill_slot(choice_id, unit_id, slot_index, true)
	_handle_apply_result(result)

func _on_overwrite_canceled() -> void:
	_clear_pending_overwrite()
	_status_label.text = GameText.text("roguelite.draft.overwrite_cancelled", "Skill replacement was cancelled.")

func _clear_pending_overwrite() -> void:
	_pending_overwrite_request["choice_id"] = ""
	_pending_overwrite_request["unit_id"] = ""
	_pending_overwrite_request["slot_index"] = -1

func _handle_apply_result(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		_status_label.text = String(result.get("message", ""))
		return
	_status_label.text = String(result.get("message", ""))
	if bool(result.get("done", true)):
		_awaiting_confirm = true
		_refresh()
		_status_label.text = GameText.text("roguelite.draft.ready_confirm", "Selections are ready. Press Confirm to continue.")
		_update_action_buttons()
	else:
		_refresh()

func _update_action_buttons() -> void:
	_abandon_button.disabled = false
	if _awaiting_confirm:
		_confirm_button.disabled = false
	else:
		var picks_remaining: int = RogueliteRun.get_draft_picks_remaining()
		_confirm_button.disabled = picks_remaining > 0
	_reselect_button.disabled = not _has_unconfirmed_selection()

func _has_unconfirmed_selection() -> bool:
	if _awaiting_confirm:
		return true
	return RogueliteRun.get_draft_picks_remaining() < _initial_picks_remaining

func _on_confirm_pressed() -> void:
	if not _awaiting_confirm:
		return
	_finalize_draft_and_leave()

func _on_abandon_pressed() -> void:
	_finalize_draft_and_leave()

func _finalize_draft_and_leave() -> void:
	var finalize_result: Dictionary = RogueliteRun.finalize_draft_after_confirm()
	if not bool(finalize_result.get("ok", false)):
		_status_label.text = String(finalize_result.get("message", ""))
		return
	var error := get_tree().change_scene_to_file(TOWER_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [TOWER_SCENE, error])

func _on_reselect_pressed() -> void:
	if not _has_unconfirmed_selection():
		return
	var result: Dictionary = RogueliteRun.restore_draft_selection_snapshot(_draft_snapshot)
	if not bool(result.get("ok", false)):
		_status_label.text = String(result.get("message", ""))
		return
	_awaiting_confirm = false
	_clear_pending_overwrite()
	_status_label.text = String(result.get("message", ""))
	_refresh()
