class_name PrePostDialoguePresenter
extends CanvasLayer

signal finished
signal line_started(index: int, line: Dictionary)

const PortraitCatalog = preload("res://scripts/dialogue/BattleDialoguePortraitCatalog.gd")
const SLOT_NAMES := ["left", "center", "right"]
const DEFAULT_SLOT_NAMES := ["left", "right"]
const ACTIVE_TINT := Color(1.0, 1.0, 1.0, 1.0)
const LISTENER_TINT := Color(0.48, 0.51, 0.58, 0.78)

var _panel: PanelContainer
var _speaker_label: Label
var _body_label: Label
var _next_button: Button
var _advance_surface: Control
var _portrait_layer: Control
var _portrait_slots: Dictionary = {}
var _portrait_catalog
var _narration_font: FontVariation
var _lines: Array = []
var _index := 0
var _playing := false

func _ready() -> void:
	layer = 40
	_portrait_catalog = PortraitCatalog.new()
	_build_advance_surface()
	_build_portrait_layer()
	_build_dialogue_panel()

func play(lines: Array) -> void:
	_lines = lines
	_index = 0
	_playing = true
	_clear_all_portraits()
	_advance_surface.show()
	_panel.show()
	_next_button.grab_focus()
	_show_current()

func _build_advance_surface() -> void:
	_advance_surface = Control.new()
	_advance_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_advance_surface.mouse_filter = Control.MOUSE_FILTER_STOP
	_advance_surface.gui_input.connect(_on_advance_surface_input)
	add_child(_advance_surface)
	_advance_surface.hide()

func _build_portrait_layer() -> void:
	_portrait_layer = Control.new()
	_portrait_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_portrait_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_portrait_layer)
	_create_portrait_slot("left", 0.00, 0.39)
	_create_portrait_slot("center", 0.305, 0.695)
	_create_portrait_slot("right", 0.61, 1.00)

func _create_portrait_slot(slot_name: String, left_anchor: float, right_anchor: float) -> void:
	var root := Control.new()
	root.name = "%s_portrait_slot" % slot_name
	root.anchor_left = left_anchor
	root.anchor_right = right_anchor
	root.anchor_top = 0.13
	root.anchor_bottom = 0.82
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.hide()
	_portrait_layer.add_child(root)
	var portrait := TextureRect.new()
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(portrait)
	_portrait_slots[slot_name] = {
		"root": root,
		"portrait": portrait,
		"unit_id": "",
		"emotion": "",
		"resolved_emotion": "",
		"portrait_data": {},
	}
	root.resized.connect(_layout_portrait.bind(slot_name))

func _build_dialogue_panel() -> void:
	var narration_base := SystemFont.new()
	narration_base.font_names = PackedStringArray(["Noto Serif CJK TC", "PMingLiU", "MingLiU", "serif"])
	_narration_font = FontVariation.new()
	_narration_font.base_font = narration_base
	# CJK system fonts often lack an italic face. Apply a real glyph slant.
	_narration_font.variation_transform = Transform2D(Vector2.RIGHT, Vector2(-0.18, 1.0), Vector2.ZERO)
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.025
	_panel.anchor_right = 0.975
	_panel.anchor_top = 0.745
	_panel.anchor_bottom = 0.975
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.z_index = 10
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.035, 0.045, 0.065, 0.96)
	panel_style.border_color = Color(0.59, 0.49, 0.31, 0.95)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 30.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_top = 18.0
	panel_style.content_margin_bottom = 14.0
	_panel.add_theme_stylebox_override("panel", panel_style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	_panel.add_child(box)
	_speaker_label = Label.new()
	_speaker_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speaker_label.add_theme_font_size_override("font_size", 25)
	_speaker_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.42))
	box.add_child(_speaker_label)
	_body_label = Label.new()
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_label.add_theme_font_size_override("font_size", 22)
	_body_label.add_theme_color_override("font_color", Color(0.93, 0.94, 0.97))
	box.add_child(_body_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 10)
	_next_button = Button.new()
	_next_button.text = GameText.text("battle_dialogue.ui.next", "Next")
	_next_button.pressed.connect(_next)
	buttons.add_child(_next_button)
	var skip := Button.new()
	skip.text = GameText.text("battle_dialogue.ui.skip", "Skip")
	skip.pressed.connect(_finish)
	buttons.add_child(skip)
	box.add_child(buttons)
	add_child(_panel)
	_panel.hide()

func _on_advance_surface_input(event: InputEvent) -> void:
	var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var touched: bool = event is InputEventScreenTouch and event.pressed
	if clicked or touched:
		get_viewport().set_input_as_handled()
		_next()

func _show_current() -> void:
	if _index >= _lines.size():
		_finish()
		return
	var line: Dictionary = _lines[_index]
	var is_narration := _is_narration_line(line)
	_speaker_label.visible = not is_narration
	_speaker_label.text = "" if is_narration else String(line.get("speaker_name", ""))
	if is_narration:
		_body_label.add_theme_font_override("font", _narration_font)
	else:
		_body_label.remove_theme_font_override("font")
	if line.has("text"):
		_body_label.text = String(line.get("text", ""))
	else:
		_body_label.text = GameText.text(String(line.get("text_key", "")), String(line.get("text_key", "")))
	_next_button.text = GameText.text("battle_dialogue.ui.close", "Close") if _index == _lines.size() - 1 else GameText.text("battle_dialogue.ui.next", "Next")
	_apply_portrait_line(line)
	line_started.emit(_index, line)

func _is_narration_line(line: Dictionary) -> bool:
	var speaker_id := String(line.get("speaker_id", line.get("speaker", ""))).strip_edges().to_lower()
	return speaker_id == "$narrator"

func _apply_portrait_line(line: Dictionary) -> void:
	var action := String(line.get("portrait_action", "show")).strip_edges().to_lower()
	if action.is_empty(): action = "show"
	var requested_slot := String(line.get("portrait_slot", "auto")).strip_edges().to_lower()
	if requested_slot.is_empty(): requested_slot = "auto"
	var unit_id := String(line.get("speaker_id", line.get("speaker", ""))).strip_edges().to_lower()
	var emotion := String(line.get("emotion", "neutral")).strip_edges().to_lower()
	if emotion.is_empty(): emotion = "neutral"
	if action == "clear":
		_clear_all_portraits()
		return
	if action == "keep":
		_refresh_portrait_emphasis(unit_id)
		return
	if action == "hide":
		var hide_slot := requested_slot if requested_slot in SLOT_NAMES else _find_unit_slot(unit_id)
		if not hide_slot.is_empty(): _clear_portrait_slot(hide_slot)
		_refresh_portrait_emphasis(unit_id)
		return
	if unit_id.is_empty() or unit_id == "$narrator" or requested_slot == "none":
		_refresh_portrait_emphasis("")
		return
	var slot_name := requested_slot if requested_slot in SLOT_NAMES else _choose_automatic_slot(unit_id)
	var previous_slot := _find_unit_slot(unit_id)
	if not previous_slot.is_empty() and previous_slot != slot_name: _clear_portrait_slot(previous_slot)
	var portrait_data: Dictionary = _portrait_catalog.resolve(unit_id, emotion, slot_name)
	if portrait_data.is_empty():
		push_warning("Dialogue portrait missing for %s (%s)." % [unit_id, emotion])
		_refresh_portrait_emphasis(unit_id)
		return
	_show_portrait(slot_name, unit_id, emotion, portrait_data)
	_refresh_portrait_emphasis(unit_id)

func _show_portrait(slot_name: String, unit_id: String, emotion: String, portrait_data: Dictionary) -> void:
	var slot: Dictionary = _portrait_slots[slot_name]
	var root: Control = slot.root
	var portrait: TextureRect = slot.portrait
	var is_unchanged := String(slot.unit_id) == unit_id and String(slot.emotion) == emotion and root.visible
	portrait.texture = portrait_data.texture
	slot["unit_id"] = unit_id
	slot["emotion"] = emotion
	slot["resolved_emotion"] = String(portrait_data.get("resolved_emotion", "neutral"))
	slot["portrait_data"] = portrait_data
	_portrait_slots[slot_name] = slot
	_layout_portrait(slot_name)
	root.show()
	if not is_unchanged:
		root.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_property(root, "modulate:a", 1.0, 0.18)

func _layout_portrait(slot_name: String) -> void:
	var slot: Dictionary = _portrait_slots[slot_name]
	var portrait: TextureRect = slot.portrait
	if portrait.texture == null: return
	var root: Control = slot.root
	var data: Dictionary = slot.portrait_data
	var framing: Dictionary = data.get("framing", {})
	portrait.scale = Vector2.ONE
	if framing.is_empty():
		portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.position += data.get("offset", Vector2.ZERO)
		portrait.scale = data.get("scale", Vector2.ONE)
		return
	# Share framing between camp and combat; silhouettes do not set camera distance.
	var texture_size := portrait.texture.get_size()
	var fit := minf(root.size.x / texture_size.x, root.size.y / texture_size.y)
	var factor := fit * 225.0 / maxf(1.0, float(framing.head_height))
	portrait.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	portrait.stretch_mode = TextureRect.STRETCH_SCALE
	portrait.size = texture_size * factor * data.get("scale", Vector2.ONE)
	portrait.position = Vector2(root.size.x * 0.5 - float(framing.head_center_x) * factor,
		100.0 * fit - float(framing.head_top) * factor) + data.get("offset", Vector2.ZERO) * fit

func _refresh_portrait_emphasis(active_unit_id: String) -> void:
	for slot_name in SLOT_NAMES:
		var slot: Dictionary = _portrait_slots[slot_name]
		var root: Control = slot.root
		if not root.visible: continue
		var tint := ACTIVE_TINT if String(slot.unit_id) == active_unit_id else LISTENER_TINT
		var alpha := root.modulate.a
		root.modulate = Color(tint.r, tint.g, tint.b, alpha)
		root.z_index = 2 if String(slot.unit_id) == active_unit_id else 0

func _choose_automatic_slot(unit_id: String) -> String:
	var existing := _find_unit_slot(unit_id)
	if not existing.is_empty(): return existing
	for slot_name in DEFAULT_SLOT_NAMES:
		if String((_portrait_slots[slot_name] as Dictionary).unit_id).is_empty(): return slot_name
	return "right"

func _find_unit_slot(unit_id: String) -> String:
	for slot_name in SLOT_NAMES:
		if String((_portrait_slots[slot_name] as Dictionary).unit_id) == unit_id: return slot_name
	return ""

func _clear_portrait_slot(slot_name: String) -> void:
	if not _portrait_slots.has(slot_name): return
	var slot: Dictionary = _portrait_slots[slot_name]
	var root: Control = slot.root
	var portrait: TextureRect = slot.portrait
	root.hide()
	root.modulate = Color.WHITE
	portrait.texture = null
	portrait.position = Vector2.ZERO
	portrait.scale = Vector2.ONE
	slot["unit_id"] = ""
	slot["emotion"] = ""
	slot["resolved_emotion"] = ""
	_portrait_slots[slot_name] = slot

func _clear_all_portraits() -> void:
	for slot_name in SLOT_NAMES: _clear_portrait_slot(slot_name)

func debug_portrait_slot(slot_name: String) -> Dictionary:
	if not _portrait_slots.has(slot_name): return {}
	var slot: Dictionary = _portrait_slots[slot_name]
	return {
		"unit_id": slot.unit_id,
		"emotion": slot.emotion,
		"resolved_emotion": slot.resolved_emotion,
		"visible": (slot.root as Control).visible,
		"has_texture": (slot.portrait as TextureRect).texture != null,
	}

func _next() -> void:
	if not _playing: return
	_index += 1
	_show_current()

func is_playing() -> bool:
	return _playing

func dismiss() -> void:
	if _playing: _finish()

func _finish() -> void:
	if not _playing: return
	_playing = false
	_advance_surface.hide()
	_panel.hide()
	_clear_all_portraits()
	finished.emit()
