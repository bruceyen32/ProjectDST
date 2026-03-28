## TutorialLevelSelectScene.gd -- Tutorial stage chooser with room for future expansion.

extends Control

const TUTORIAL_LEVELS := [
	{
		"title": "Tutorial 01: Oil and Fire",
		"description": "Learn how oil ignites into fire and controls enemy movement.",
		"scene_path": "res://scenes/battle/OilFireTutorialScene.tscn",
		"enabled": true,
	},
	{
		"title": "Tutorial 02: Water and Lightning",
		"description": "Electrify connected water pools with Thunder Lance to paralyze crossing enemies.",
		"scene_path": "res://scenes/battle/WaterElectricTutorialScene.tscn",
		"enabled": true,
	},
	{
		"title": "Exam 01: Goblin Camp",
		"description": "High-pressure battle with elevated archers, oil traps, and water routes. Use teleport and elemental combos to break the defense.",
		"scene_path": "res://scenes/battle/GoblinCampExamScene.tscn",
		"enabled": true,
	},
	{
		"title": "[Dev] Random Map Generator",
		"description": "Sandbox scene for testing procedural map generation. Adjust size, tile types, and surfaces, then click Generate Random Map. Save Config to keep the result.",
		"scene_path": "res://scenes/battle/RandomMapTestScene.tscn",
		"enabled": true,
	},
]

@onready var level_list: VBoxContainer = $Root/Panel/Content/LevelList
@onready var footer_label: Label = $Root/Panel/Content/Footer

func _ready() -> void:
	_build_level_buttons()
	footer_label.text = "More tutorials can be added in scripts/ui/TutorialLevelSelectScene.gd"

func _build_level_buttons() -> void:
	for child in level_list.get_children():
		child.queue_free()

	for level in TUTORIAL_LEVELS:
		var card := _create_level_card(level)
		level_list.add_child(card)

func _create_level_card(level: Dictionary) -> Control:
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 6)

	var title_button := Button.new()
	title_button.text = String(level.get("title", "Tutorial"))
	title_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_button.custom_minimum_size = Vector2(0.0, 44.0)
	title_button.disabled = not bool(level.get("enabled", false))

	if not title_button.disabled:
		var scene_path: String = String(level.get("scene_path", ""))
		title_button.pressed.connect(func() -> void:
			_open_tutorial(scene_path)
		)

	var description := Label.new()
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.text = String(level.get("description", ""))
	description.modulate = Color(0.82, 0.86, 0.92)

	card.add_child(title_button)
	card.add_child(description)
	return card

func _open_tutorial(scene_path: String) -> void:
	if scene_path.is_empty():
		return
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [scene_path, error])
