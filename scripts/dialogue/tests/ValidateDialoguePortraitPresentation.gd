extends SceneTree

const Presenter = preload("res://scripts/dialogue/PrePostDialoguePresenter.gd")

var failures := 0

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var background := TextureRect.new()
	background.texture = load("res://docs/design/forest_boundary_runtime_preview.png")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	root.add_child(background)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.3)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var presenter = Presenter.new()
	root.add_child(presenter)
	await process_frame
	# Check all independently drawn orientations, using the real presenter layout.
	var ids := ["player_warrior", "player_mage", "player_rogue", "player_cleric"]
	for index in range(ids.size()):
		presenter.play([
			{"speaker_id": ids[index], "speaker_name": ids[index], "text": "四人立繪：頭部尺寸與取景校正", "portrait_slot": "left"},
			{"speaker_id": ids[(index + 1) % ids.size()], "speaker_name": ids[(index + 1) % ids.size()], "text": "出發區與戰鬥使用相同大小、相同位置。", "portrait_slot": "right"}])
		presenter._next()
		await create_timer(0.25).timeout
		var head_sizes: Array[float] = []
		var head_tops: Array[float] = []
		for side in ["left", "right"]:
			var slot: Dictionary = presenter._portrait_slots[side]
			var framing: Dictionary = slot.portrait_data.framing
			var factor: float = slot.portrait.size.y / slot.portrait.texture.get_height()
			head_sizes.append(float(framing.head_height) * factor)
			head_tops.append(slot.portrait.position.y + float(framing.head_top) * factor)
			_check(is_equal_approx(slot.root.anchor_top, 0.13), "combat and departure share portrait anchors")
		_check(absf(head_sizes[0] - head_sizes[1]) < 1.0, "head sizes differ between characters")
		_check(absf(head_tops[0] - head_tops[1]) < 1.0, "head heights differ between characters")
		if DisplayServer.get_name() != "headless":
			await _save_preview("res://docs/design/dialogue-framing-pair-%d.png" % index)
	presenter.dismiss()
	presenter.play([
		{"speaker_id": "player_warrior", "speaker_name": "Eir", "text_key": "battle_dialogue.pre_battle.pre_battle_standard.0", "emotion": "steady", "portrait_slot": "left", "portrait_action": "show"},
		{"speaker_id": "player_mage", "speaker_name": "Lena", "text_key": "battle_dialogue.pre_battle.pre_battle_standard.1", "emotion": "focused", "portrait_slot": "right", "portrait_action": "show"},
		{"speaker_id": "player_cleric", "speaker_name": "Sister Lyra", "text_key": "battle_dialogue.pre_battle.pre_battle_standard.2", "emotion": "relieved", "portrait_slot": "left", "portrait_action": "replace"},
	])
	await create_timer(0.25).timeout
	presenter._next()
	await create_timer(0.25).timeout
	_check(presenter.debug_portrait_slot("left").visible, "left portrait did not persist")
	_check(presenter.debug_portrait_slot("right").visible, "right portrait did not enter")
	await _save_preview("res://docs/design/battle-dialogue-portraits-runtime-preview.png")
	presenter._next()
	await create_timer(0.25).timeout
	_check(presenter.debug_portrait_slot("left").unit_id == "player_cleric", "third participant did not replace the directed side")
	_check(not presenter.debug_portrait_slot("center").visible, "ordinary third participant unexpectedly consumed the center slot")
	await _save_preview("res://docs/design/battle-dialogue-third-actor-replacement-runtime-preview.png")
	presenter._apply_portrait_line({"speaker_id": "player_rogue", "emotion": "neutral", "portrait_slot": "center", "portrait_action": "show"})
	_check(presenter.debug_portrait_slot("center").visible, "explicit story direction can still use the center slot")
	print("Dialogue portrait presentation: %d failures" % failures)
	quit(1 if failures else 0)

func _save_preview(path: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(path)
	_check(error == OK, "failed to save %s" % path)

func _check(condition: bool, message: String) -> void:
	if condition: return
	failures += 1
	push_error(message)
