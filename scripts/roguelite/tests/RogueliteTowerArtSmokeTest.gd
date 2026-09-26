extends SceneTree

const Tower = preload("res://scenes/roguelite/RogueliteTowerScene.tscn")

func _init() -> void:
	call_deferred("_run")

func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_root().get_texture().get_image().save_png("res://.godot/tower_%s.png" % label)

func _run() -> void:
	var run = root.get_node("RogueliteRun")
	run.start_new_run()
	var tower = Tower.instantiate()
	root.add_child(tower)
	await process_frame
	await process_frame
	await _capture("doors")
	assert(tower._paper.texture != null and tower._void.texture != null)
	for door in tower._door_buttons_by_id.values():
		assert(door.get_node("Wood").texture != null)
	tower._set_overview_visible(true)
	await create_timer(0.22).timeout
	var halfway: float = tower._view_progress
	assert(halfway > 0 and halfway < 1)
	await _capture("transition")
	halfway = tower._view_progress
	tower._set_overview_visible(false)
	assert(is_equal_approx(tower._view_progress, halfway), "reversing must not snap progress")
	await create_timer(0.7).timeout
	assert(is_zero_approx(tower._view_progress))
	tower._set_overview_visible(true)
	await create_timer(0.75).timeout
	assert(is_equal_approx(tower._view_progress, 1))
	assert(not tower._door_layer.visible, "party and scenery are absent from pure map UI")
	for id in tower._door_buttons_by_id:
		var door: Button = tower._door_buttons_by_id[id]
		var symbol: TextureRect = door.get_node("Symbol")
		var target: Vector2 = tower._map_canvas.global_position + tower._node_positions[id]
		assert((symbol.global_position + symbol.size * 0.5).distance_to(target) < 1, "door symbol lands exactly on its route node")
	await _capture("map")
	# Layout remains valid for every supported number of simultaneous doors.
	var originals: Dictionary = tower._node_rows_by_id.duplicate(true)
	for count in range(2, 6):
		var remaining := count
		for id in tower._node_rows_by_id:
			tower._node_rows_by_id[id]["status"] = "available" if remaining > 0 else "locked"
			remaining -= 1
		tower._rebuild_doors()
		tower._set_overview_visible(false, false)
		await process_frame
		assert(tower._door_buttons_by_id.size() == count)
		for door in tower._door_buttons_by_id.values():
			assert(door.position.x >= 0 and door.position.x + door.size.x <= tower._door_stage.size.x)
	tower._node_rows_by_id = originals
	tower._rebuild_doors()
	tower._set_overview_visible(false, false)
	# Consecutive upward wheel intent is applied after the transition.
	tower._set_overview_visible(true)
	var start_scroll: int = tower._map_scroll.scroll_vertical
	tower._queued_scroll = 96
	await create_timer(0.75).timeout
	assert(tower._map_scroll.scroll_vertical == maxi(0, start_scroll - 96))
	tower.queue_free()
	await process_frame
	print("[RogueliteTowerArtSmokeTest] PASS")
	quit()
