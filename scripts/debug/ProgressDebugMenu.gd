extends CanvasLayer
## Development-only, staged edits. F8 works even while dialogue is showing.

var _surface: Control
var _flags_box: VBoxContainer
var _quests_box: VBoxContainer
var _flag_controls: Dictionary = {}
var _quest_controls: Dictionary = {}
var _draft: Dictionary = {}
var _status: Label
var _was_paused := false
var _new_flag: LineEdit
var _new_type: OptionButton
var _new_quest: LineEdit
var _tabs: TabContainer

func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.is_debug_build():
		set_process_input(false)
		return
	_build_ui()

func _run_service():
	return get_node("/root/RogueliteRun")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			if _surface.visible: close_menu()
			else: open_menu()
			get_viewport().set_input_as_handled()
		elif _surface.visible and event.keycode == KEY_ESCAPE:
			close_menu()
			get_viewport().set_input_as_handled()

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label

func _build_ui() -> void:
	var launcher := Button.new()
	launcher.text = "進度除錯 F8"
	launcher.anchor_left = 0.5
	launcher.anchor_right = 0.5
	launcher.offset_left = -85
	launcher.offset_right = 85
	launcher.offset_top = 8
	launcher.offset_bottom = 44
	launcher.pressed.connect(open_menu)
	add_child(launcher)
	_surface = Control.new()
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_surface)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.02, 0.03, 0.93)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface.add_child(shade)
	var panel := PanelContainer.new()
	panel.anchor_left = 0.06
	panel.anchor_right = 0.94
	panel.anchor_top = 0.06
	panel.anchor_bottom = 0.94
	var style := StyleBoxFlat.new()
	style.bg_color = Color("18202b")
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	_surface.add_child(panel)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft JhengHei", "Noto Sans CJK TC", "sans-serif"])
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 19
	panel.theme = theme
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	_label(box, "劇情／任務進度（目前存檔）").add_theme_font_size_override("font_size", 27)
	_label(box, "遊戲已暫停。修改先留在草稿，套用才寫入存檔；不會重置角色、遺物或路線。")
	var presets := HBoxContainer.new()
	box.add_child(presets)
	_label(presets, "第一章快捷設定：")
	for i in range(4):
		_button(presets, ["從開場重看", "出發前", "第一戰前", "第一戰已通過"][i], _preset.bind(i))
	var tabs := TabContainer.new()
	_tabs = tabs
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(tabs)
	_flags_box = _tab(tabs, "劇情／自訂旗標")
	_quests_box = _tab(tabs, "任務狀態／階段")
	_status = _label(box, "")
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var footer := HBoxContainer.new()
	box.add_child(footer)
	_button(footer, "套用到存檔", _apply)
	_button(footer, "重新讀取／丟棄草稿", _refresh)
	_button(footer, "還原上次套用", _undo)
	_button(footer, "關閉（F8／Esc）", close_menu)
	_surface.hide()

func _tab(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box

func open_menu() -> void:
	if _surface == null or _surface.visible: return
	_was_paused = get_tree().paused
	get_tree().paused = true
	_refresh()
	_surface.show()

func close_menu() -> void:
	if _surface == null or not _surface.visible: return
	_surface.hide()
	get_tree().paused = _was_paused

func _refresh() -> void:
	_draft = _run_service().get_progress_snapshot()
	_rebuild()
	_status.text = "已讀取存檔進度。已載入的劇情不會立刻重播；套用後回到前庭／下一次入場才重新判斷。"

func _rebuild() -> void:
	for box in [_flags_box, _quests_box]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_flag_controls.clear()
	_quest_controls.clear()
	var keys: Array = _run_service().STORY_PROGRESS_LABELS.keys()
	var custom: Array = _draft.flags.keys()
	custom.sort()
	for id in custom:
		if not keys.has(id): keys.append(id)
	for id in keys:
		var row := HBoxContainer.new()
		_flags_box.add_child(row)
		var label := _label(row, String(_run_service().STORY_PROGRESS_LABELS.get(id, id)))
		label.custom_minimum_size.x = 340
		label.tooltip_text = id
		var value: Variant = _draft.flags[id]
		var control: Control
		if value is bool:
			control = CheckBox.new()
			control.text = "已達成／啟用"
			control.button_pressed = value
		else:
			control = LineEdit.new()
			control.text = str(value)
			control.custom_minimum_size.x = 200
		row.add_child(control)
		_flag_controls[id] = {"control": control, "type": typeof(value)}
		_label(row, String(id)).modulate = Color(0.65, 0.7, 0.78)
	var add_flag := HBoxContainer.new()
	_flags_box.add_child(add_flag)
	_new_flag = LineEdit.new()
	_new_flag.placeholder_text = "自訂旗標 ID（如 quest.caravan.clue_count）"
	_new_flag.custom_minimum_size.x = 460
	add_flag.add_child(_new_flag)
	_new_type = OptionButton.new()
	for text in ["布林", "整數", "文字"]: _new_type.add_item(text)
	add_flag.add_child(_new_type)
	_button(add_flag, "新增旗標", _add_flag)
	var quest_ids: Array = _draft.quests.keys()
	quest_ids.sort()
	for id in quest_ids:
		var data: Dictionary = _draft.quests[id]
		var row := HBoxContainer.new()
		_quests_box.add_child(row)
		_label(row, id).custom_minimum_size.x = 210
		var status := OptionButton.new()
		var states := ["available", "active", "completed", "failed"]
		if not String(data.get("state", "available")) in states: states.append(data.state)
		for state in states: status.add_item(state)
		status.select(states.find(String(data.get("state", "available"))))
		row.add_child(status)
		var stage := LineEdit.new()
		stage.text = String(data.get("stage", "offer"))
		stage.placeholder_text = "任務階段"
		stage.custom_minimum_size.x = 210
		row.add_child(stage)
		var flags := LineEdit.new()
		flags.text = ",".join(data.get("flags", []))
		flags.placeholder_text = "任務旗標（逗號分隔）"
		flags.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(flags)
		_quest_controls[id] = {"state": status, "stage": stage, "flags": flags}
	var add_quest := HBoxContainer.new()
	_quests_box.add_child(add_quest)
	_new_quest = LineEdit.new()
	_new_quest.placeholder_text = "新增任務 ID（如 caravan_search）"
	_new_quest.custom_minimum_size.x = 460
	add_quest.add_child(_new_quest)
	_button(add_quest, "新增任務", _add_quest)
	_label(_quests_box, "available：可接取　active：進行中　completed：已完成　failed：失敗\n階段與旗標需填遊戲實際使用的 ID；此選單只改進度，不直接發獎勵。")

func _collect() -> bool:
	for id in _flag_controls:
		var row: Dictionary = _flag_controls[id]
		if row.type == TYPE_BOOL: _draft.flags[id] = row.control.button_pressed
		elif row.type in [TYPE_INT, TYPE_FLOAT]:
			var text := String(row.control.text)
			if not text.is_valid_float() or (row.type == TYPE_INT and not text.is_valid_int()):
				_status.text = "旗標 %s 的數字格式不正確。" % id
				return false
			_draft.flags[id] = int(text) if row.type == TYPE_INT else float(text)
		else: _draft.flags[id] = row.control.text
	for id in _quest_controls:
		var row: Dictionary = _quest_controls[id]
		_draft.quests[id] = {"state": row.state.get_item_text(row.state.selected), "stage": row.stage.text,
			"flags": Array(String(row.flags.text).split(",", false))}
	return true

func _preset(index: int) -> void:
	if not _collect(): return
	var ids: Array = _run_service().STORY_PROGRESS_LABELS.keys()
	for i in range(ids.size()): _draft.flags[ids[i]] = i < index if index < 3 else true
	_rebuild()
	_status.text = "已設定第一章草稿；按套用才會更新存檔。"

func _add_flag() -> void:
	if not _collect(): return
	var id := _new_flag.text.strip_edges().to_lower()
	if id.is_empty() or _draft.flags.has(id):
		_status.text = "名稱不可空白或重複。"
		return
	_draft.flags[id] = [false, 0, ""][_new_type.selected]
	_rebuild()

func _add_quest() -> void:
	if not _collect(): return
	var id := _new_quest.text.strip_edges()
	if id.is_empty() or _draft.quests.has(id):
		_status.text = "名稱不可空白或重複。"
		return
	_draft.quests[id] = {"state": "available", "stage": "offer", "flags": []}
	_rebuild()

func _apply() -> void:
	if not _collect(): return
	var result: Dictionary = _run_service().apply_progress_snapshot(_draft.flags, _draft.quests)
	_status.text = String(result.message)

func _undo() -> void:
	var result: Dictionary = _run_service().undo_progress_edit()
	_refresh()
	_status.text = String(result.message)
