extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const TEST_LEVEL_MENU_SCENE := "res://scenes/ui/TestLevelSelectScene.tscn"
const WORLD_NODE_MAP_TEST_SCENE := "res://scenes/world/TownScene.tscn"
const ROGUELITE_MODE_SCENE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"

func _ready() -> void:
	_build_ui()

func _build_ui() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 48)
	root.add_theme_constant_override("margin_top", 36)
	root.add_theme_constant_override("margin_right", 48)
	root.add_theme_constant_override("margin_bottom", 36)
	add_child(root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(520, 0)
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var title := Label.new()
	title.text = "ProjectDST"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Prototype Main Menu"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.modulate = Color(0.78, 0.82, 0.88, 1.0)
	content.add_child(subtitle)

	content.add_child(HSeparator.new())

	content.add_child(_make_menu_button("New Game", false, "Campaign flow not implemented yet."))
	content.add_child(_make_menu_button("Load Game", false, "Save/load flow not implemented yet."))
	content.add_child(_make_menu_button("Settings", false, "Settings menu not implemented yet."))
	content.add_child(_make_menu_button(GameText.text("menu.roguelite.title", "Roguelite Expedition"), true, GameText.text("menu.roguelite.desc", "Prepare in the mad wizard's magical staging space, then challenge branching tower routes with post-battle draft and wipe rerolls."), _open_roguelite_mode))
	content.add_child(_make_menu_button("World Narrative Test", true, "Enter town, then depart to world node-map exploration flow.", _open_world_narrative_test))
	content.add_child(_make_menu_button("Test Levels", true, "Tutorials and random battle mode.", _open_test_levels))
	content.add_child(_make_menu_button("Credits", false, "Placeholder entry for future menu expansion."))

	var footer := Label.new()
	footer.text = "World Narrative Test and Test Levels are playable in this prototype build."
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.modulate = Color(0.67, 0.72, 0.8, 1.0)
	content.add_child(footer)

func _make_menu_button(title: String, enabled: bool, description: String, action: Callable = Callable()) -> Control:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 4)

	var button := Button.new()
	button.text = title
	button.custom_minimum_size = Vector2(0, 48)
	button.disabled = not enabled
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if enabled and action.is_valid():
		button.pressed.connect(action)
	wrap.add_child(button)

	var label := Label.new()
	label.text = description
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color(0.78, 0.82, 0.88, 1.0) if enabled else Color(0.55, 0.58, 0.62, 1.0)
	wrap.add_child(label)
	return wrap

func _open_test_levels() -> void:
	var error := get_tree().change_scene_to_file(TEST_LEVEL_MENU_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [TEST_LEVEL_MENU_SCENE, error])

func _open_world_narrative_test() -> void:
	var error := get_tree().change_scene_to_file(WORLD_NODE_MAP_TEST_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [WORLD_NODE_MAP_TEST_SCENE, error])

func _open_roguelite_mode() -> void:
	if RogueliteRun != null and RogueliteRun.has_method("prepare_menu_entry"):
		RogueliteRun.prepare_menu_entry()
	var error := get_tree().change_scene_to_file(ROGUELITE_MODE_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [ROGUELITE_MODE_SCENE, error])
