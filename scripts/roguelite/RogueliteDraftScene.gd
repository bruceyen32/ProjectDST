extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const TOWER_SCENE := "res://scenes/roguelite/RogueliteTowerScene.tscn"
const DraftCardScene = preload("res://scenes/roguelite/RogueliteDraftCard.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _subtitle_label: Label = %SubtitleLabel
@onready var _choice_row: HBoxContainer = %ChoiceRow
@onready var _status_label: Label = %StatusLabel

func _ready() -> void:
	_title_label.text = GameText.text("roguelite.draft.title", "Post-floor Draft")
	_refresh()

func _refresh() -> void:
	for child in _choice_row.get_children():
		child.queue_free()
	var picks_remaining: int = RogueliteRun.get_draft_picks_remaining()
	if picks_remaining > 1:
		_subtitle_label.text = GameText.text("roguelite.draft.subtitle_pick2", "Pick 2 from 5.")
	else:
		_subtitle_label.text = GameText.text("roguelite.draft.subtitle_pick1", "Pick 1 more.")
	for choice in RogueliteRun.get_draft_choices():
		var card = DraftCardScene.instantiate()
		card.choice_selected.connect(_on_choice_selected)
		_choice_row.add_child(card)
		card.bind(choice)
	if _choice_row.get_child_count() == 0:
		_status_label.text = GameText.text("roguelite.draft.empty", "No draft choices are waiting.")

func _on_choice_selected(choice_id: String) -> void:
	var result: Dictionary = RogueliteRun.apply_draft_choice(choice_id)
	if not bool(result.get("ok", false)):
		_status_label.text = String(result.get("message", ""))
		return
	if bool(result.get("done", true)):
		var error := get_tree().change_scene_to_file(TOWER_SCENE)
		if error != OK:
			push_error("Failed to change scene to %s (error %d)" % [TOWER_SCENE, error])
	else:
		_refresh()