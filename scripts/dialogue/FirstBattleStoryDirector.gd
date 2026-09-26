extends Node
## Fixed overhead staging: party focus -> enemy reveal -> restore tactical view.

const Story = preload("res://scripts/dialogue/ChapterOneStory.gd")
const Presenter = preload("res://scripts/dialogue/PrePostDialoguePresenter.gd")
var presenter
var _scene
var _pan: Tween
var _enemies_spawned := false
var _home_position := Vector2.ZERO

func play(scene) -> void:
	_scene = scene
	var run := get_node("/root/RogueliteRun")
	if run.has_seen_dialogue("story.ch01.first_battle", "profile"):
		_reveal_enemies()
		return
	# Let the normal deferred auto-fit complete before saving the tactical view.
	_scene.input_handler.set_process_unhandled_input(false)
	_scene.camera.set_process(false)
	_scene.camera.set_process_unhandled_input(false)
	_scene.battle_ui.hide()
	await get_tree().process_frame
	_home_position = _scene.camera.position
	_focus_cell(Vector2i(0, 3))
	presenter = Presenter.new()
	presenter.name = "FirstBattleDialogue"
	_scene.add_child(presenter)
	presenter.line_started.connect(_on_line_started)
	presenter.play(Story.lines("first_battle"))
	await presenter.finished
	# Skip must land in exactly the same playable state as full playback.
	_reveal_enemies()
	if _pan != null: _pan.kill()
	_scene.camera.position = _home_position
	_scene.camera.set_process(true)
	_scene.camera.set_process_unhandled_input(true)
	_scene.input_handler.set_process_unhandled_input(true)
	_scene.battle_ui.show()
	run.record_seen_dialogue("story.ch01.first_battle", "profile")
	presenter.queue_free()

func _on_line_started(_index: int, line: Dictionary) -> void:
	match String(line.get("text_key", "")):
		"story.ch01.first_battle.lyra.1":
			_reveal_enemies()
			_focus_cell(Vector2i(0, -3))
		"story.ch01.first_battle.eir.1":
			_focus_cell(Vector2i(0, 3))

func _reveal_enemies() -> void:
	if _enemies_spawned: return
	_enemies_spawned = true
	_scene._spawn_story_enemies()

func _focus_cell(cell: Vector2i) -> void:
	if _pan != null: _pan.kill()
	var target: Vector2 = _scene._grid().to_global(_scene._grid().cell_to_world(cell))
	_pan = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_pan.tween_property(_scene.camera, "position", target, 0.55)
