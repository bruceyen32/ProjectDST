## Level selection scene for map editor.
## Path → Scan → Dropdown → Edit / Create flow.

extends Control

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const EDIT_BATTLE_LEVEL_SCENE := "res://scenes/battle/EditBattleLevelScene.tscn"
const DEFAULT_LEVELS_DIR := "res://resources/levels/"

const LevelConfigData = preload("res://scripts/battle/LevelConfigData.gd")

var _current_dir: String = DEFAULT_LEVELS_DIR
var _scanned_files: Array[Dictionary] = []  # [{title, path}]

var _path_input: LineEdit
var _status_label: Label
var _level_dropdown: OptionButton
var _edit_btn: Button
var _width_spin: SpinBox
var _height_spin: SpinBox
var _base_height_spin: SpinBox
var _name_input: LineEdit
var _create_btn: Button

func _ready() -> void:
	_build_ui()
	_scan_directory(DEFAULT_LEVELS_DIR)

func _build_ui() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 48)
	root.add_theme_constant_override("margin_top", 32)
	root.add_theme_constant_override("margin_right", 48)
	root.add_theme_constant_override("margin_bottom", 32)
	add_child(root)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(560, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	root.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var title := Label.new()
	title.text = "Map Editor - Level Select"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	content.add_child(title)

	content.add_child(HSeparator.new())

	# ── Directory picker ────────────────────────────────────────────
	_build_dir_row(content)

	content.add_child(HSeparator.new())

	# ── Edit existing level ─────────────────────────────────────────
	_build_edit_section(content)

	content.add_child(HSeparator.new())

	# ── Create new level ────────────────────────────────────────────
	_build_create_section(content)

	content.add_child(HSeparator.new())

	var back_btn := Button.new()
	back_btn.text = "Back to Main Menu"
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.pressed.connect(_go_back_to_main_menu)
	content.add_child(back_btn)

func _build_dir_row(parent: Control) -> void:
	var header := Label.new()
	header.text = "Resource Directory"
	header.add_theme_font_size_override("font_size", 14)
	parent.add_child(header)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	_path_input = LineEdit.new()
	_path_input.text = DEFAULT_LEVELS_DIR
	_path_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_path_input.placeholder_text = "res://resources/levels/"
	row.add_child(_path_input)

	var scan_btn := Button.new()
	scan_btn.text = "Scan"
	scan_btn.pressed.connect(func(): _scan_directory(_path_input.text))
	row.add_child(scan_btn)

	_status_label = Label.new()
	_status_label.modulate = Color(0.7, 0.75, 0.8, 1.0)
	parent.add_child(_status_label)

func _build_edit_section(parent: Control) -> void:
	var header := Label.new()
	header.text = "Edit Existing Level"
	header.add_theme_font_size_override("font_size", 16)
	parent.add_child(header)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = "Level File"
	lbl.custom_minimum_size = Vector2(90, 0)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(lbl)

	_level_dropdown = OptionButton.new()
	_level_dropdown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_level_dropdown)

	_edit_btn = Button.new()
	_edit_btn.text = "Edit"
	_edit_btn.disabled = true
	_edit_btn.pressed.connect(_on_edit_pressed)
	row.add_child(_edit_btn)

func _build_create_section(parent: Control) -> void:
	var header := Label.new()
	header.text = "Create New Level"
	header.add_theme_font_size_override("font_size", 16)
	parent.add_child(header)

	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 12)
	parent.add_child(grid)

	# Width
	var wlbl := Label.new()
	wlbl.text = "Width"
	wlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(wlbl)
	_width_spin = SpinBox.new()
	_width_spin.min_value = 4
	_width_spin.max_value = 32
	_width_spin.value = 16
	_width_spin.custom_minimum_size = Vector2(80, 0)
	grid.add_child(_width_spin)

	# Height
	var hlbl := Label.new()
	hlbl.text = "Height"
	hlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(hlbl)
	_height_spin = SpinBox.new()
	_height_spin.min_value = 4
	_height_spin.max_value = 32
	_height_spin.value = 16
	_height_spin.custom_minimum_size = Vector2(80, 0)
	grid.add_child(_height_spin)

	# Name
	var nlbl := Label.new()
	nlbl.text = "Name"
	nlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(nlbl)
	_name_input = LineEdit.new()
	_name_input.placeholder_text = "my_new_level"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(_name_input)

	# Base Height
	var bhlbl := Label.new()
	bhlbl.text = "BaseH"
	bhlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(bhlbl)
	_base_height_spin = SpinBox.new()
	_base_height_spin.min_value = 0
	_base_height_spin.max_value = 5
	_base_height_spin.value = 0
	_base_height_spin.custom_minimum_size = Vector2(60, 0)
	grid.add_child(_base_height_spin)

	_create_btn = Button.new()
	_create_btn.text = "Create and Edit"
	_create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_create_btn.pressed.connect(_on_create_pressed)
	parent.add_child(_create_btn)

## Scan a directory for .tres files and refresh the dropdown.
func _scan_directory(dir_path: String) -> void:
	_current_dir = dir_path.strip_edges()
	if not _current_dir.ends_with("/"):
		_current_dir += "/"

	_scanned_files.clear()
	var dir = DirAccess.open(_current_dir)
	if dir == null:
		_status_label.text = "Directory not found: %s" % _current_dir
		_status_label.modulate = Color(1.0, 0.5, 0.5, 1.0)
		_refresh_dropdown()
		return

	dir.list_dir_begin()
	var file_name = dir.get_next()
	while file_name != "":
		if file_name.ends_with(".tres") and not file_name.begins_with("."):
			_scanned_files.append({
				"title": file_name.trim_suffix(".tres"),
				"path": _current_dir + file_name
			})
		file_name = dir.get_next()

	_scanned_files.sort_custom(func(a, b): return a["title"] < b["title"])
	_status_label.text = "%d file(s) found." % _scanned_files.size()
	_status_label.modulate = Color(0.7, 0.75, 0.8, 1.0)
	_refresh_dropdown()

func _refresh_dropdown() -> void:
	_level_dropdown.clear()
	for entry in _scanned_files:
		_level_dropdown.add_item(entry["title"])
	_edit_btn.disabled = _scanned_files.is_empty()

func _on_edit_pressed() -> void:
	var idx := _level_dropdown.selected
	if idx < 0 or idx >= _scanned_files.size():
		return
	var level_config = ResourceLoader.load(_scanned_files[idx]["path"])
	if level_config == null:
		push_error("Failed to load level config: %s" % _scanned_files[idx]["path"])
		return
	_enter_edit_mode(level_config)

func _on_create_pressed() -> void:
	var raw_name: String = _name_input.text.strip_edges()
	if raw_name.is_empty():
		raw_name = "new_level_%d" % randi_range(1000, 9999)
	var file_name := raw_name.to_snake_case()
	if not file_name.ends_with("_level"):
		file_name += "_level"
	file_name += ".tres"

	var level_config = LevelConfigData.new()
	level_config.map_size = Vector2i(int(_width_spin.value), int(_height_spin.value))
	level_config.base_height = int(_base_height_spin.value)
	level_config.resource_path = _current_dir + file_name
	_enter_edit_mode(level_config)

func _enter_edit_mode(level_config: LevelConfigData) -> void:
	# Store level config for the edit scene to pick up
	get_tree().root.set_meta("pending_level_config", level_config)
	
	# Change to edit scene
	var error = get_tree().change_scene_to_file(EDIT_BATTLE_LEVEL_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [EDIT_BATTLE_LEVEL_SCENE, error])
		get_tree().root.remove_meta("pending_level_config")

func _go_back_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [MAIN_MENU_SCENE, error])
