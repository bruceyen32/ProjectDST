extends Control
## Illustrated tactical-view tower base. The painted residents use interaction hotspots.
## Keep this scene path stable for existing tower/battle return transitions.

const BASE_DATA_PATH := "res://resources/world/tower_base.json"
const NPC_DATA_PATH := "res://resources/world/npcs/roguelite_magical_space_npcs.json"
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const DialoguePresenter = preload("res://scripts/dialogue/PrePostDialoguePresenter.gd")
const ChapterOneStory = preload("res://scripts/dialogue/ChapterOneStory.gd")
const PARTY_OVERLAY = preload("res://scenes/roguelite/RoguelitePartyStatusOverlay.tscn")
const ROGUELITE_TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const DESIGN_SIZE := Vector2(1600, 900)
const INK := Color("172d2b")
const GOLD := Color("d4b77f")
const PAPER := Color("f2e9d5")
const MUTED := Color("b2c2b5")

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")
var _data: Dictionary = {}
var _residents: Array = []
var _canvas: Control
var _resident_layer: Control
var _serif: SystemFont
var _depart_button: Button
var _hint_label: Label
var _party_status_label: Label
var _selected_resident := ""
var _resident_dialogue
var _modal: Control
var _composition_rows: VBoxContainer
var _skill_rows: VBoxContainer
var _modal_status: Label
var _overlay: CanvasLayer
var _return_focus: Control
var _story_dialogue
var _story_busy := false

func _ready() -> void:
	RogueliteRun.ensure_town_session()
	_data = _read_json(BASE_DATA_PATH)
	_residents = _data.get("residents", []).duplicate(true)
	var npc_data := _read_json(NPC_DATA_PATH)
	_residents.append_array(npc_data.get("areas", {}).get("tower_base", []))
	_residents.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["position"][1]) < float(b["position"][1]))
	_build_ui()
	resized.connect(_fit_layout)
	_fit_layout()
	_refresh_ui()
	_depart_button.grab_focus()
	call_deferred("_play_opening")

func _play_opening() -> void:
	await _play_story("opening")

func _play_story(sequence: String) -> void:
	var id := "story.ch01." + sequence
	if RogueliteRun.has_seen_dialogue(id, "profile"): return
	_story_busy = true
	_set_room_focus(false)
	_story_dialogue = DialoguePresenter.new()
	_story_dialogue.name = "ChapterOneDialogue"
	add_child(_story_dialogue)
	_story_dialogue.play(ChapterOneStory.lines(sequence))
	await _story_dialogue.finished
	RogueliteRun.record_seen_dialogue(id, "profile")
	_story_dialogue.queue_free()
	_story_busy = false
	_set_room_focus(true)
	_depart_button.grab_focus()

func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Cannot read tower base data: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid tower base data: %s" % path)
		return {}
	return parsed

func _text(key: Variant) -> String:
	return GameText.text(String(key))

func _fit_layout() -> void:
	var ratio := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_canvas.scale = Vector2.ONE * ratio
	_canvas.position = (size - DESIGN_SIZE * ratio) * 0.5

func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = INK
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_canvas = Control.new()
	_canvas.name = "TowerBaseCanvas"
	_canvas.size = DESIGN_SIZE
	add_child(_canvas)
	_serif = SystemFont.new()
	_serif.font_names = PackedStringArray(["Noto Serif CJK TC", "PMingLiU", "MingLiU", "serif"])
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Noto Sans CJK TC", "Microsoft JhengHei", "sans-serif"])
	var ui_theme := Theme.new()
	ui_theme.default_font = font
	ui_theme.default_font_size = 17
	for kind in ["Button", "OptionButton", "MenuButton"]:
		ui_theme.set_stylebox("normal", kind, _style(Color("243d37"), Color("647465")))
		ui_theme.set_stylebox("hover", kind, _style(Color("3a5547"), GOLD))
		ui_theme.set_stylebox("pressed", kind, _style(INK, GOLD))
		ui_theme.set_stylebox("focus", kind, _style(Color(0, 0, 0, 0), PAPER, 2))
		ui_theme.set_color("font_color", kind, PAPER)
		ui_theme.set_color("font_hover_color", kind, PAPER)
	ui_theme.set_color("font_color", "Label", PAPER)
	_canvas.theme = ui_theme
	var background := TextureRect.new()
	background.texture = load(String(_data.get("background", "")))
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_SCALE
	background.size = DESIGN_SIZE
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(background)
	# The controls frame the illustration instead of turning it back into a stage.
	_shade(Vector2.ZERO, Vector2(1600, 116), Color(0.025, 0.035, 0.04, 0.78))
	_shade(Vector2(0, 786), Vector2(1600, 114), Color(0.025, 0.035, 0.04, 0.92))
	_label(_canvas, _text(_data.get("eyebrow_key", "")), Vector2(44, 18), Vector2(430, 22), 11, GOLD)
	_label(_canvas, _text(_data.get("title_key", "")), Vector2(43, 42), Vector2(420, 47), 34, PAPER, true)
	_label(_canvas, _text(_data.get("subtitle_key", "")), Vector2(45, 88), Vector2(760, 22), 12, MUTED)
	_button(_canvas, GameText.text("roguelite.space.main_menu"), Vector2(1362, 35), Vector2(194, 44), _on_return_menu_pressed, "ReturnMenu")
	_resident_layer = Control.new()
	_resident_layer.name = "Residents"
	_resident_layer.size = DESIGN_SIZE
	_resident_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_resident_layer)
	_hint_label = _label(_canvas, _text(_data.get("welcome_key", "")), Vector2(44, 807), Vector2(490, 60), 16, PAPER)
	_party_status_label = _label(_canvas, "", Vector2(518, 804), Vector2(350, 65), 14, MUTED)
	_button(_canvas, GameText.text("roguelite.space.prepare_party"), Vector2(886, 808), Vector2(180, 52), _open_preparation, "PrepareParty")
	_button(_canvas, GameText.text("roguelite.space.party_relics"), Vector2(1082, 808), Vector2(210, 52), _on_open_party_loadout_pressed, "PartyRelics")
	_depart_button = _button(_canvas, GameText.text("roguelite.space.ascend_button"), Vector2(1308, 800), Vector2(248, 68), _on_depart_pressed, "DepartTower")
	_depart_button.add_theme_stylebox_override("normal", _style(Color("8c7247"), GOLD))
	_depart_button.add_theme_stylebox_override("disabled", _style(Color("39423a"), Color("697269")))
	_depart_button.add_theme_color_override("font_disabled_color", Color("b9b9a2"))
	_resident_dialogue = DialoguePresenter.new()
	_resident_dialogue.name = "ResidentDialogue"
	_resident_dialogue.finished.connect(_on_resident_dialogue_finished)
	add_child(_resident_dialogue)
	_build_preparation()

func _shade(at: Vector2, dimensions: Vector2, color: Color) -> void:
	var shade := ColorRect.new()
	shade.position = at
	shade.size = dimensions
	shade.color = color
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(shade)

func _style(fill: Color, border: Color, width := 1) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = border
	result.set_border_width_all(width)
	result.content_margin_left = 16
	result.content_margin_right = 16
	result.content_margin_top = 8
	result.content_margin_bottom = 8
	return result

func _label(parent: Node, value: String, at: Vector2, dimensions: Vector2, font_size := 18, color := PAPER, serif := false) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.size = dimensions
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if serif:
		label.add_theme_font_override("font", _serif)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _button(parent: Node, title: String, at: Vector2, dimensions: Vector2, action: Callable, node_name := "") -> Button:
	var button := Button.new()
	if not node_name.is_empty():
		button.name = node_name
	button.text = title
	button.position = at
	button.size = dimensions
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _resident_name(unit_id: String) -> String:
	for resident in _residents:
		if String(resident.get("unit_id", "")) == unit_id:
			return _text(resident.get("name_key", ""))
	return unit_id

func _clear_children(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _refresh_ui() -> void:
	_refresh_residents()
	var names: PackedStringArray = []
	var ready_count := 0
	for unit_id in RogueliteRun.get_party_unit_ids():
		names.append(_resident_name(unit_id))
		var slots: Array[String] = RogueliteRun.get_party_skill_slots(unit_id)
		if slots.size() >= 2 and not slots[0].is_empty() and not slots[1].is_empty():
			ready_count += 1
	_party_status_label.text = " · ".join(names) + "\n" + GameText.text("roguelite.space.core_ready_format") % [ready_count, RogueliteRun.get_max_party_size()]
	_depart_button.disabled = not RogueliteRun.can_depart_town()
	_depart_button.tooltip_text = "" if not _depart_button.disabled else GameText.text("roguelite.space.starting_skills.required")

func _refresh_residents() -> void:
	_clear_children(_resident_layer)
	var unlocked: Array[String] = RogueliteRun.get_unlocked_hero_class_ids()
	for resident in _residents:
		var class_id := String(resident.get("class_id", ""))
		if not class_id.is_empty() and not unlocked.has(class_id):
			continue
		var rest_texture_path := String(resident.get("rest_texture", ""))
		if rest_texture_path.is_empty() and not bool(resident.get("painted_in_background", true)):
			continue
		var dimensions: Array = resident.get("size", [260, 260])
		var feet: Array = resident.get("position", [300, 700])
		var sprite_size := Vector2(float(dimensions[0]), float(dimensions[1]))
		var location := Vector2(float(feet[0]), float(feet[1])) - Vector2(sprite_size.x * 0.5, sprite_size.y)
		var id := String(resident.get("id", ""))
		var hit := _button(_resident_layer, "", location, sprite_size, _show_resident.bind(id), "Resident_" + id)
		if not rest_texture_path.is_empty():
			var rest_sprite := TextureRect.new()
			rest_sprite.name = "RestSprite"
			rest_sprite.texture = load(rest_texture_path)
			rest_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rest_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			rest_sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rest_sprite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			rest_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hit.add_child(rest_sprite)
		hit.set_meta("resident_id", id)
		hit.set_meta("unit_id", String(resident.get("unit_id", "")))
		hit.accessibility_name = _text(resident.get("name_key", ""))
		hit.accessibility_description = _text(resident.get("place_key", ""))
		hit.tooltip_text = hit.accessibility_name + " · " + _text(resident.get("place_key", ""))
		hit.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		hit.add_theme_stylebox_override("hover", _style(Color(0.78, 0.60, 0.30, 0.08), Color(0.84, 0.70, 0.42, 0.55), 2))
		hit.add_theme_stylebox_override("pressed", _style(Color(0.78, 0.60, 0.30, 0.14), GOLD, 2))
		hit.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), GOLD, 2))

func _show_resident(id: String) -> void:
	if _story_busy: return
	if id.is_empty():
		_selected_resident = ""
		if is_instance_valid(_resident_dialogue): _resident_dialogue.dismiss()
		return
	for resident in _residents:
		if String(resident.get("id", "")) != id:
			continue
		_selected_resident = id
		var description := _text(resident.get("description_key", ""))
		var spoken_line := _text(resident.get("line_key", ""))
		var lines: Array = []
		if not description.is_empty():
			lines.append({
				"speaker_id": "$narrator",
				"speaker_name": GameText.text("battle_dialogue.ui.narrator", "Narrator"),
				"text": description,
				"emotion": "neutral",
				"portrait_slot": "none",
				"portrait_action": "clear",
			})
		lines.append({
			"speaker_id": String(resident.get("unit_id", "")),
			"speaker_name": _text(resident.get("name_key", "")),
			"text": spoken_line,
			"emotion": String(resident.get("dialogue_emotion", "neutral")),
			"portrait_slot": String(resident.get("dialogue_slot", "left")),
			"portrait_action": "show",
		})
		_resident_dialogue.play(lines)
		return
	_selected_resident = ""

func _on_resident_dialogue_finished() -> void:
	_selected_resident = ""

func _build_preparation() -> void:
	_modal = Control.new()
	_modal.name = "PreparationModal"
	_modal.size = DESIGN_SIZE
	_modal.visible = false
	_canvas.add_child(_modal)
	var scrim := ColorRect.new()
	scrim.size = DESIGN_SIZE
	scrim.color = Color(0.02, 0.045, 0.04, 0.80)
	_modal.add_child(scrim)
	var panel := Panel.new()
	panel.position = Vector2(230, 110)
	panel.size = Vector2(1140, 680)
	panel.add_theme_stylebox_override("panel", _style(INK, GOLD))
	_modal.add_child(panel)
	_label(panel, GameText.text("roguelite.space.preparation.title"), Vector2(32, 23), Vector2(850, 50), 32, PAPER, true)
	_label(panel, GameText.text("roguelite.space.preparation.hint"), Vector2(34, 80), Vector2(1000, 35), 17, MUTED)
	_button(panel, GameText.text("roguelite.space.done"), Vector2(968, 25), Vector2(138, 48), _close_preparation, "ClosePreparation")
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(32, 133)
	scroll.size = Vector2(1076, 424)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	scroll.add_child(content)
	_composition_rows = VBoxContainer.new()
	_composition_rows.name = "CompositionRows"
	_composition_rows.add_theme_constant_override("separation", 7)
	content.add_child(_composition_rows)
	var separator := HSeparator.new()
	content.add_child(separator)
	_skill_rows = VBoxContainer.new()
	_skill_rows.name = "SkillRows"
	_skill_rows.add_theme_constant_override("separation", 10)
	content.add_child(_skill_rows)
	_modal_status = _label(panel, "", Vector2(32, 573), Vector2(715, 55), 16, GOLD)
	if OS.is_debug_build():
		_button(panel, GameText.text("roguelite.space.debug.unlock_shaman"), Vector2(799, 582), Vector2(307, 42), _on_unlock_shaman_pressed, "UnlockShaman")
		var proof_menu := MenuButton.new()
		proof_menu.text = GameText.text("roguelite.space.debug.build_proof")
		proof_menu.position = Vector2(32, 632)
		proof_menu.size = Vector2(274, 30)
		panel.add_child(proof_menu)
		var popup := proof_menu.get_popup()
		for proof_id in ["collision", "firefoot", "oilshade", "tideguard", "ridge"]:
			popup.add_item(GameText.text("roguelite.debug.proof.%s" % proof_id, proof_id.capitalize()))
			popup.set_item_metadata(popup.item_count - 1, proof_id)
		popup.id_pressed.connect(_on_proof_selected.bind(popup))

func _open_preparation() -> void:
	if _story_busy: return
	_return_focus = get_viewport().gui_get_focus_owner()
	_refresh_preparation()
	_modal.show()
	_modal.find_child("ClosePreparation", true, false).grab_focus()
	# Prevent Tab navigation reaching room controls behind the modal.
	_set_room_focus(false)

func _set_room_focus(enabled: bool) -> void:
	for button in _canvas.find_children("*", "BaseButton", true, false):
		if not _modal.is_ancestor_of(button):
			button.focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE

func _close_preparation() -> void:
	_modal.hide()
	_set_room_focus(true)
	_refresh_ui()
	if is_instance_valid(_return_focus):
		_return_focus.grab_focus()

func _refresh_preparation() -> void:
	_clear_children(_composition_rows)
	_clear_children(_skill_rows)
	var unlocked: Array[String] = RogueliteRun.get_unlocked_hero_class_ids()
	for row in RogueliteRun.get_party_composition_rows():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		_composition_rows.add_child(line)
		var label := Label.new()
		label.text = GameText.text("roguelite.space.companion_format") % (int(row.get("slot_index", 0)) + 1)
		label.custom_minimum_size = Vector2(145, 36)
		line.add_child(label)
		var picker := OptionButton.new()
		picker.name = "PartySlot%d" % int(row.get("slot_index", 0))
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for class_id in unlocked:
			picker.add_item(GameText.text("class.%s.name" % class_id, class_id.capitalize()))
			picker.set_item_metadata(picker.item_count - 1, class_id)
			if class_id == String(row.get("class_id", "")):
				picker.select(picker.item_count - 1)
		line.add_child(picker)
		picker.item_selected.connect(_on_party_class_selected.bind(int(row.get("slot_index", 0)), picker))
	for row in RogueliteRun.get_party_summary_rows():
		var unit_id := String(row.get("unit_id", ""))
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		_skill_rows.add_child(line)
		var label := Label.new()
		label.text = _resident_name(unit_id)
		label.custom_minimum_size = Vector2(145, 38)
		line.add_child(label)
		var slots: Array[String] = RogueliteRun.get_party_skill_slots(unit_id)
		var pickers: Array[OptionButton] = []
		for slot in range(2):
			var picker := OptionButton.new()
			picker.name = "%s_Core%d" % [unit_id, slot]
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			picker.add_item(GameText.text("roguelite.space.choose_core_format") % (slot + 1))
			for skill_id in RogueliteRun.get_starting_skill_candidates(unit_id):
				var other := String(slots[1 - slot]) if slots.size() >= 2 else ""
				if skill_id == other:
					continue
				var skill = SkillDataCsvLoader.load_skill(skill_id)
				picker.add_item(skill.get_display_name() if skill != null else skill_id)
				picker.set_item_metadata(picker.item_count - 1, skill_id)
				if slots.size() >= 2 and skill_id == slots[slot]:
					picker.select(picker.item_count - 1)
			line.add_child(picker)
			pickers.append(picker)
		for picker in pickers:
			picker.item_selected.connect(_on_starting_skill_pair_selected.bind(unit_id, pickers[0], pickers[1]))

func _on_party_class_selected(_index: int, slot_index: int, picker: OptionButton) -> void:
	var result: Dictionary = RogueliteRun.set_party_member_class(slot_index, String(picker.get_item_metadata(picker.selected)))
	_modal_status.text = String(result.get("message", ""))
	_refresh_preparation()
	_refresh_ui()
	_set_room_focus(false)
	_modal.find_child("PartySlot%d" % slot_index, true, false).grab_focus()

func _on_starting_skill_pair_selected(_index: int, unit_id: String, first: OptionButton, second: OptionButton) -> void:
	if first.selected <= 0 or second.selected <= 0:
		return
	var result: Dictionary = RogueliteRun.set_starting_skill_pair(unit_id, String(first.get_item_metadata(first.selected)), String(second.get_item_metadata(second.selected)))
	_modal_status.text = String(result.get("message", ""))
	_refresh_preparation()
	_refresh_ui()
	_set_room_focus(false)
	_modal.find_child("%s_Core0" % unit_id, true, false).grab_focus()

func _on_unlock_shaman_pressed() -> void:
	if not OS.is_debug_build():
		return
	var result: Dictionary = RogueliteRun.unlock_hero_class_for_testing("shaman")
	_modal_status.text = String(result.get("message", ""))
	_refresh_preparation()
	_refresh_ui()
	_set_room_focus(false)

func _on_open_party_loadout_pressed() -> void:
	if _story_busy: return
	if is_instance_valid(_overlay):
		return
	_overlay = PARTY_OVERLAY.instantiate()
	add_child(_overlay)
	for child in _overlay.get_children():
		if child is Control:
			child.theme = _canvas.theme
	_overlay.open_with_run(RogueliteRun)
	_set_room_focus(false)
	_overlay._close_button.grab_focus()
	_overlay.closed.connect(_on_loadout_closed)

func _on_loadout_closed() -> void:
	_set_room_focus(true)
	_refresh_ui()
	_canvas.find_child("PartyRelics", true, false).grab_focus()

func _on_proof_selected(index: int, popup: PopupMenu) -> void:
	var result: Dictionary = RogueliteRun.debug_start_proof(String(popup.get_item_metadata(index)))
	if not bool(result.get("ok", false)):
		_modal_status.text = String(result.get("message", ""))
		return
	_change_scene(String(result.get("scene", "")))

func _on_depart_pressed() -> void:
	if _story_busy: return
	if not RogueliteRun.can_depart_town():
		_open_preparation()
		return
	await _play_story("first_departure")
	_change_scene(ROGUELITE_TOWER_SCENE)

func _on_return_menu_pressed() -> void:
	if _story_busy: return
	_change_scene(MAIN_MENU_SCENE)

func _change_scene(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		_hint_label.text = GameText.text("roguelite.space.scene_load_failed")
		push_error("Cannot open %s (error %d)" % [path, error])

func _unhandled_key_input(event: InputEvent) -> void:
	if _story_busy: return
	if event.is_action_pressed("ui_cancel") and not is_instance_valid(_overlay):
		if _modal.visible:
			_close_preparation()
		else:
			_show_resident("")
		get_viewport().set_input_as_handled()
