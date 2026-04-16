## EditBattleLevelScene.gd -- Scene for editing map levels from the Map Editor menu.
## Inherits from BaseBattleLevelScene and enables edit mode.

extends "res://scripts/battle/BaseBattleLevelScene.gd"

const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const LEVEL_SELECT_SCENE := "res://scenes/ui/LevelSelectEditorScene.tscn"

func _get_default_level_config() -> LevelConfigData:
	# Return a minimal valid config - the level will be provided by LevelSelectEditorScene
	# via the pending_level_config meta if a specific level is being edited
	var config = LevelConfigData.new()
	config.map_size = Vector2i(16, 16)
	return config

func _ready() -> void:
	super()
	_add_back_button_to_editor()

func _add_back_button_to_editor() -> void:
	if _editor_ui_layer == null:
		return
	# Use a full-rect Control so child anchors reference the full viewport.
	var full_rect := Control.new()
	full_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	full_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_editor_ui_layer.add_child(full_rect)

	var btn := Button.new()
	btn.text = "← Level Select"
	btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	btn.offset_left = 12
	btn.offset_bottom = -12
	btn.offset_right = 172
	btn.offset_top = -52
	btn.pressed.connect(_go_back_to_level_select)
	full_rect.add_child(btn)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			_go_back_to_level_select()

func _process(_delta: float) -> void:
	pass  # Keeps _unhandled_input active through process mode.

func _go_back_to_level_select() -> void:
	var error := get_tree().change_scene_to_file(LEVEL_SELECT_SCENE)
	if error != OK:
		push_error("Failed to return to level select (error %d)" % error)
		# Fallback to main menu if level select fails
		error = get_tree().change_scene_to_file(MAIN_MENU_SCENE)
		if error != OK:
			push_error("Failed to return to main menu (error %d)" % error)
