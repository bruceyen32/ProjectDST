extends Control
class_name WorldDialogueOverlay

signal dialogue_completed(result: Dictionary)

var _dialogue_def: Dictionary = {}
var _steps_by_id: Dictionary = {}
var _current_step_id := ""

var _portrait_tex: Dictionary = {}
var _portrait_name: Dictionary = {}
var _speaker_label: Label
var _text_label: Label
var _choice_list: VBoxContainer
var _continue_button: Button

func _ready() -> void:
	_build_ui()

func start_dialogue(dialogue_def: Dictionary) -> void:
	_dialogue_def = dialogue_def
	_steps_by_id.clear()
	_current_step_id = ""

	var steps: Array = dialogue_def.get("steps", [])
	for step_raw in steps:
		if typeof(step_raw) != TYPE_DICTIONARY:
			continue
		var step: Dictionary = step_raw
		var step_id := String(step.get("id", "")).strip_edges()
		if step_id.is_empty():
			continue
		_steps_by_id[step_id] = step

	if steps.is_empty():
		dialogue_completed.emit({})
		return

	var first_step: Dictionary = steps[0]
	_current_step_id = String(first_step.get("id", "")).strip_edges()
	if _current_step_id.is_empty():
		dialogue_completed.emit({})
		return
	_render_current_step()

func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.04, 0.06, 0.72)
	add_child(backdrop)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 24)
	root.add_theme_constant_override("margin_top", 24)
	root.add_theme_constant_override("margin_right", 24)
	root.add_theme_constant_override("margin_bottom", 24)
	add_child(root)

	var layout := VBoxContainer.new()
	layout.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 14)
	root.add_child(layout)

	var portraits_row := HBoxContainer.new()
	portraits_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	portraits_row.add_theme_constant_override("separation", 16)
	layout.add_child(portraits_row)

	for slot in ["left", "center", "right"]:
		var slot_box := VBoxContainer.new()
		slot_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_box.alignment = BoxContainer.ALIGNMENT_CENTER
		portraits_row.add_child(slot_box)

		var frame := PanelContainer.new()
		frame.custom_minimum_size = Vector2(220, 280)
		slot_box.add_child(frame)

		var texture := TextureRect.new()
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		texture.custom_minimum_size = Vector2(220, 280)
		texture.modulate = Color(0.72, 0.76, 0.84, 0.65)
		frame.add_child(texture)
		_portrait_tex[slot] = texture

		var name_label := Label.new()
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.text = ""
		slot_box.add_child(name_label)
		_portrait_name[slot] = name_label

	var dialogue_panel := PanelContainer.new()
	dialogue_panel.custom_minimum_size = Vector2(0, 250)
	layout.add_child(dialogue_panel)

	var dialogue_content := VBoxContainer.new()
	dialogue_content.add_theme_constant_override("separation", 10)
	dialogue_panel.add_child(dialogue_content)

	_speaker_label = Label.new()
	_speaker_label.add_theme_font_size_override("font_size", 20)
	dialogue_content.add_child(_speaker_label)

	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.custom_minimum_size = Vector2(0, 88)
	_text_label.add_theme_font_size_override("font_size", 16)
	dialogue_content.add_child(_text_label)

	_choice_list = VBoxContainer.new()
	_choice_list.add_theme_constant_override("separation", 8)
	dialogue_content.add_child(_choice_list)

	_continue_button = Button.new()
	_continue_button.text = "繼續"
	_continue_button.custom_minimum_size = Vector2(0, 38)
	_continue_button.pressed.connect(_on_continue_pressed)
	dialogue_content.add_child(_continue_button)

func _render_current_step() -> void:
	if not _steps_by_id.has(_current_step_id):
		dialogue_completed.emit({})
		queue_free()
		return

	var step: Dictionary = _steps_by_id[_current_step_id]
	_speaker_label.text = String(step.get("speaker", "旁白"))
	_text_label.text = String(step.get("text", ""))

	for child in _choice_list.get_children():
		child.queue_free()

	var portraits: Array = step.get("portraits", [])
	_apply_portraits(portraits)

	var choices: Array = step.get("choices", [])
	if choices.is_empty():
		_continue_button.visible = true
		var next_id := String(step.get("next", "")).strip_edges()
		_continue_button.disabled = next_id.is_empty()
	else:
		_continue_button.visible = false
		for choice_raw in choices:
			if typeof(choice_raw) != TYPE_DICTIONARY:
				continue
			var choice: Dictionary = choice_raw
			var choice_btn := Button.new()
			choice_btn.text = String(choice.get("text", "未命名選項"))
			choice_btn.custom_minimum_size = Vector2(0, 38)
			choice_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			choice_btn.pressed.connect(_on_choice_selected.bind(choice))
			_choice_list.add_child(choice_btn)

func _apply_portraits(raw_portraits: Array) -> void:
	for slot in ["left", "center", "right"]:
		var texture: TextureRect = _portrait_tex[slot]
		var label: Label = _portrait_name[slot]
		texture.texture = null
		texture.self_modulate = Color(0.72, 0.76, 0.84, 0.65)
		label.text = ""

	for portrait_raw in raw_portraits:
		if typeof(portrait_raw) != TYPE_DICTIONARY:
			continue
		var portrait: Dictionary = portrait_raw
		var slot := String(portrait.get("slot", "")).strip_edges()
		if not _portrait_tex.has(slot):
			continue
		var texture: TextureRect = _portrait_tex[slot]
		var label: Label = _portrait_name[slot]
		label.text = String(portrait.get("name", ""))
		var image_path := String(portrait.get("image_path", "")).strip_edges()
		if not image_path.is_empty() and ResourceLoader.exists(image_path):
			texture.texture = load(image_path)
			texture.self_modulate = Color.WHITE
		else:
			texture.texture = null
			texture.self_modulate = Color(0.72, 0.76, 0.84, 0.65)

func _on_continue_pressed() -> void:
	if not _steps_by_id.has(_current_step_id):
		dialogue_completed.emit({})
		queue_free()
		return
	var step: Dictionary = _steps_by_id[_current_step_id]
	var next_id := String(step.get("next", "")).strip_edges()
	if next_id.is_empty() or not _steps_by_id.has(next_id):
		dialogue_completed.emit({})
		queue_free()
		return
	_current_step_id = next_id
	_render_current_step()

func _on_choice_selected(choice: Dictionary) -> void:
	var effects: Variant = choice.get("effects", {})
	var result: Dictionary = effects if typeof(effects) == TYPE_DICTIONARY else {}
	dialogue_completed.emit(result)
	queue_free()
