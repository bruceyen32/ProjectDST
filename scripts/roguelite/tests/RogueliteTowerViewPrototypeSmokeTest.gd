extends SceneTree

const TowerScene = preload("res://scenes/roguelite/RogueliteTowerScene.tscn")

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var run = get_root().get_node_or_null("RogueliteRun")
	assert(run != null, "RogueliteRun autoload is required")
	run.start_new_run()

	var tower := TowerScene.instantiate()
	get_root().add_child(tower)
	await process_frame
	await process_frame

	var available_ids: Array[String] = []
	for row in run.get_tower_nodes():
		if String((row as Dictionary).get("status", "locked")) == "available":
			available_ids.append(String((row as Dictionary).get("id", "")))
	var door_stage := tower.get_node("Margin/RootVBox/ContentRow/MapPanel/DoorLayer/DoorStage")
	assert(door_stage.get_child_count() == available_ids.size(), "door count matches currently available route nodes")
	var party_foreground := tower.get_node("Margin/RootVBox/ContentRow/MapPanel/DoorLayer/PartyForeground")
	assert(party_foreground.get_child_count() == 4, "the close door view frames four party members from behind")
	assert(not bool(tower.get("_showing_overview")), "the tower opens in the immersive door view")

	var first_door := door_stage.get_child(0) as Button
	assert(first_door.position.y + first_door.size.y * 0.5 <= door_stage.size.y * 0.55, "doors remain centered in the upper half of the room")
	var first_id := String(first_door.get_meta("node_id", ""))
	assert(available_ids.has(first_id), "every placeholder door points to an available node")
	first_door.emit_signal("pressed")
	assert(String(run.get_selected_tower_node().get("id", "")) == first_id, "door selection uses the same route selection state")

	# A previously visited scroll position must not win over the party's current node.
	var current_id := first_id
	run._run_state["current_node_id"] = current_id
	var expected_focus: Vector2 = tower.get("_node_positions").get(current_id, Vector2.ZERO)
	var map_scroll_before_focus := tower.get_node("Margin/RootVBox/ContentRow/MapPanel/MapScroll") as ScrollContainer
	map_scroll_before_focus.scroll_vertical = 0
	tower.call("_set_overview_visible", true, false)
	assert(bool(tower.get("_showing_overview")), "the route overview can be opened")
	assert(tower.get_node("Margin/RootVBox/ContentRow/MapPanel/MapScroll").modulate.a > 0.99, "the route overview becomes visible")
	var expected_scroll := int(clampf(expected_focus.y - map_scroll_before_focus.size.y * 0.5, 0.0, maxf(0.0, tower.get_node("Margin/RootVBox/ContentRow/MapPanel/MapScroll/MapCanvas").custom_minimum_size.y - map_scroll_before_focus.size.y)))
	assert(abs(map_scroll_before_focus.scroll_vertical - expected_scroll) <= 1, "opening the overview centers the current tower node")
	var map_scroll := tower.get_node("Margin/RootVBox/ContentRow/MapPanel/MapScroll") as ScrollContainer
	var scroll_bar := map_scroll.get_v_scroll_bar()
	scroll_bar.value = maxf(scroll_bar.min_value, scroll_bar.max_value - scroll_bar.page)
	assert(bool(tower.call("_is_route_scroll_at_bottom")), "the extra downward wheel gesture is enabled only at the route bottom")
	tower.call("_set_overview_visible", false, false)
	assert(not bool(tower.get("_showing_overview")), "the door view can be restored")
	assert(tower.get_node("Margin/RootVBox/ContentRow/MapPanel/DoorLayer").visible, "the door layer is restored")

	print("[RogueliteTowerViewPrototypeSmokeTest] PASS")
	quit(0)
