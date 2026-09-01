extends Control

const RNG_SETTINGS_CFG := "res://resources/config/random_generator_settings.cfg"
const MAIN_MENU_SCENE := "res://scenes/ui/MainMenuScene.tscn"
const RANDOM_BATTLE_SCENE := "res://scenes/battle/RandomBattleScene.tscn"
const GameText = preload("res://scripts/localization/GameText.gd")

const TEST_LEVELS := [
	{
		"title_key": "test.enemy_pipeline.title",
		"description_key": "test.enemy_pipeline.desc",
		"scene_path": "res://scenes/battle/EnemySkillPipelineEncounter.tscn",
	},
	{
		"title_key": "test.enemy_fire_water.title",
		"description_key": "test.enemy_fire_water.desc",
		"scene_path": "res://scenes/battle/FireWaterEncounter.tscn",
	},
	{
		"title_key": "test.enemy_machine.title",
		"description_key": "test.enemy_machine.desc",
		"scene_path": "res://scenes/battle/MachineEncounter.tscn",
	},
	{
		"title_key": "test.enemy_second_wave.title",
		"description_key": "test.enemy_second_wave.desc",
		"scene_path": "res://scenes/battle/SecondWaveEncounter.tscn",
	},
	{
		"title": "[Dev] Random Map Generator",
		"description": "Editor sandbox for procedural map generation.",
		"scene_path": "res://scenes/battle/RandomMapTestScene.tscn",
	},
]

var _difficulty_defs: Array[Dictionary] = []
var _default_difficulty_idx: int = 1
var _difficulty_option: OptionButton
var _footer_label: Label

func _ready() -> void:
	_load_difficulty_settings()
	_build_ui()

func _load_difficulty_settings() -> void:
	var labels: Array = ["Easy", "Normal", "Hard", "V.Hard"]
	var counts: Array = [2, 3, 4, 5]
	var cfg := ConfigFile.new()
	if cfg.load(RNG_SETTINGS_CFG) == OK:
		var cfg_labels: Array = cfg.get_value("difficulty", "labels", labels)
		var cfg_counts: Array = cfg.get_value("difficulty", "enemy_counts", counts)
		var cfg_default: int = int(cfg.get_value("difficulty", "default_index", _default_difficulty_idx))
		if cfg_labels.size() == cfg_counts.size() and not cfg_labels.is_empty():
			labels = cfg_labels
			counts = cfg_counts
			_default_difficulty_idx = cfg_default
	_difficulty_defs.clear()
	for i in range(mini(labels.size(), counts.size())):
		_difficulty_defs.append({"label": String(labels[i]), "count": int(counts[i])})
	if _difficulty_defs.is_empty():
		_difficulty_defs = [
			{"label": "Easy", "count": 2},
			{"label": "Normal", "count": 3},
			{"label": "Hard", "count": 4},
			{"label": "V.Hard", "count": 5},
		]
	_default_difficulty_idx = clampi(_default_difficulty_idx, 0, _difficulty_defs.size() - 1)

func _build_ui() -> void:
	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("margin_left", 24)
	root.add_theme_constant_override("margin_top", 24)
	root.add_theme_constant_override("margin_right", 24)
	root.add_theme_constant_override("margin_bottom", 24)
	add_child(root)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(panel)

	var content := VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var title := Label.new()
	title.text = "Test Stage Select"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	content.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Random battle and map tools. In battle: Q / E rotate view, wheel zooms, middle mouse pans."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.modulate = Color(0.8, 0.84, 0.9, 1.0)
	content.add_child(subtitle)

	content.add_child(_create_random_battle_card())
	content.add_child(HSeparator.new())

	var list := VBoxContainer.new()
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	content.add_child(list)
	for level in TEST_LEVELS:
		list.add_child(_create_level_card(level))

	content.add_child(HSeparator.new())
	var nav_row := HBoxContainer.new()
	content.add_child(nav_row)

	var back_btn := Button.new()
	back_btn.text = "Back to Main Menu"
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.pressed.connect(_go_back_to_main_menu)
	nav_row.add_child(back_btn)

	_footer_label = Label.new()
	_footer_label.text = "鏡頭測試：Q 左轉、E 右轉、滾輪縮放、中鍵拖曳。"
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.modulate = Color(0.62, 0.68, 0.75, 1.0)
	content.add_child(_footer_label)

func _create_random_battle_card() -> Control:
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "Random Battle Mode"
	title.add_theme_font_size_override("font_size", 18)
	card.add_child(title)

	var desc := Label.new()
	desc.text = "Generates a fresh battle map at runtime using the same procedural generator as the editor tools."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.modulate = Color(0.82, 0.86, 0.92, 1.0)
	card.add_child(desc)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var diff_label := Label.new()
	diff_label.text = "Difficulty"
	diff_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(diff_label)

	_difficulty_option = OptionButton.new()
	_difficulty_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(_difficulty_defs.size()):
		var d: Dictionary = _difficulty_defs[i]
		_difficulty_option.add_item("%s (%d enemies)" % [String(d["label"]), int(d["count"])], i)
	_difficulty_option.select(_default_difficulty_idx)
	row.add_child(_difficulty_option)

	var start_btn := Button.new()
	start_btn.text = "Start Random Battle"
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.custom_minimum_size = Vector2(0, 42)
	start_btn.pressed.connect(_start_random_battle)
	card.add_child(start_btn)

	return card

func _create_level_card(level: Dictionary) -> Control:
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", 4)

	var button := Button.new()
	button.text = GameText.text(String(level.get("title_key", "")), String(level.get("title", "Test Stage")))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, 42)
	var scene_path: String = String(level.get("scene_path", ""))
	button.pressed.connect(func() -> void:
		_open_scene(scene_path)
	)
	card.add_child(button)

	var desc := Label.new()
	desc.text = GameText.text(String(level.get("description_key", "")), String(level.get("description", "")))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.modulate = Color(0.82, 0.86, 0.92, 1.0)
	card.add_child(desc)
	return card

func _start_random_battle() -> void:
	var packed := load(RANDOM_BATTLE_SCENE) as PackedScene
	if packed == null:
		push_error("Failed to load random battle scene: %s" % RANDOM_BATTLE_SCENE)
		return
	var next_scene := packed.instantiate()
	next_scene.set("difficulty_index", _difficulty_option.get_selected())
	var tree := get_tree()
	var current := tree.current_scene
	tree.root.add_child(next_scene)
	tree.current_scene = next_scene
	if current != null:
		current.queue_free()

func _open_scene(scene_path: String) -> void:
	if scene_path.is_empty():
		return
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [scene_path, error])

func _go_back_to_main_menu() -> void:
	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [MAIN_MENU_SCENE, error])
