extends SceneTree

const Presenter = preload("res://scripts/dialogue/PrePostDialoguePresenter.gd")
const PortraitCatalog = preload("res://scripts/dialogue/BattleDialoguePortraitCatalog.gd")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var portrait_catalog = PortraitCatalog.new()
	for unit_id in ["player_warrior", "player_mage", "player_rogue", "player_cleric"]:
		var portrait: Dictionary = portrait_catalog.resolve(unit_id, "neutral")
		assert(not portrait.is_empty() and portrait.texture != null, "%s portrait resolves" % unit_id)
		var right_portrait: Dictionary = portrait_catalog.resolve(unit_id, "neutral", "right")
		assert(not right_portrait.is_empty() and right_portrait.texture != null, "%s right portrait resolves" % unit_id)
		assert(right_portrait.texture.resource_path != portrait.texture.resource_path, "%s right slot uses an independent left-facing portrait" % unit_id)
	var presenter = Presenter.new()
	root.add_child(presenter)
	await process_frame
	presenter.play([
		{"speaker_id": "player_warrior", "speaker_name": "A", "text_key": "test.line.a", "emotion": "angry", "portrait_slot": "left", "portrait_action": "show"},
		{"speaker_id": "player_mage", "speaker_name": "B", "text_key": "test.line.b", "emotion": "focused", "portrait_slot": "right", "portrait_action": "show"},
	])
	assert(presenter._advance_surface.visible)
	var left: Dictionary = presenter.debug_portrait_slot("left")
	assert(left.visible and left.has_texture and left.unit_id == "player_warrior")
	assert(left.emotion == "angry" and left.resolved_emotion == "neutral", "Missing emotion art falls back to neutral without losing the requested emotion tag")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(4, 4)
	presenter._on_advance_surface_input(click)
	assert(presenter._index == 1, "click outside dialogue panel advances")
	var right: Dictionary = presenter.debug_portrait_slot("right")
	assert(right.visible and right.has_texture and right.unit_id == "player_mage")
	assert(presenter.debug_portrait_slot("left").visible, "Earlier portrait state persists while another speaker enters")
	assert(presenter._choose_automatic_slot("player_rogue") == "right", "automatic placement never consumes the center slot")
	presenter._apply_portrait_line({"speaker_id": "player_cleric", "emotion": "relieved", "portrait_slot": "right", "portrait_action": "replace"})
	assert(presenter.debug_portrait_slot("right").unit_id == "player_cleric", "replace changes only the requested slot")
	presenter._apply_portrait_line({"speaker_id": "player_cleric", "portrait_slot": "right", "portrait_action": "hide"})
	assert(not presenter.debug_portrait_slot("right").visible, "hide removes one portrait without clearing the panel")
	presenter._on_advance_surface_input(click)
	assert(not presenter._advance_surface.visible)
	assert(not presenter._panel.visible)
	presenter.queue_free()
	await process_frame
	print("[ValidateDialogueClickAnywhere] PASS")
	quit()
