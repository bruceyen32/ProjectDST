extends SceneTree

class MockGrid extends Node2D:
	var hex_size := 20.0
	var map_radius := 1
	var extent := 2

	func get_all_cells() -> Array:
		var cells := []
		for y in range(-extent, extent + 1):
			for x in range(-extent, extent + 1):
				cells.append(Vector2i(x, y))
		return cells

	func get_all_hexes() -> Array:
		return get_all_cells()

	func cell_to_world(cell: Vector2i) -> Vector2:
		return Vector2(cell.x * 36.0, cell.y * 22.0)

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var grid := MockGrid.new()
	root.add_child(grid)
	var camera := MapCameraController.new()
	root.add_child(camera)
	camera.auto_fit_battlefield = true
	camera.min_zoom = 0.5
	camera.max_zoom = 2.5
	camera.set_grid_ref(grid)
	camera.fit_battlefield_to_view()
	var small_zoom := camera.zoom.x
	var expected_limited_zoom := lerpf(small_zoom, camera.min_zoom, camera.zoom_out_range_ratio)
	camera._set_zoom_level(camera.min_zoom)
	assert(is_equal_approx(camera.zoom.x, expected_limited_zoom), "zoom-out range must be reduced to 20 percent of the previous range")
	camera.zoom = Vector2.ONE * small_zoom
	camera.refresh_limits()
	var small_limit_width := camera.limit_right - camera.limit_left
	camera.position = Vector2(10000.0, 10000.0)
	camera._clamp_position_to_limits()
	var small_clamped_position := camera.position
	camera.position = Vector2(-10000.0, -10000.0)
	camera._clamp_position_to_limits()
	assert(camera.position.distance_to(small_clamped_position) < 1.0, "small battlefields should not pan outside the viewport")
	grid.extent = 10
	camera.refresh_limits()
	var large_limit_width := camera.limit_right - camera.limit_left
	camera.zoom = Vector2.ONE * camera.max_zoom
	camera.position = Vector2(10000.0, 0.0)
	camera._clamp_position_to_limits()
	var large_right := camera.position.x
	camera.position = Vector2(-10000.0, 0.0)
	camera._clamp_position_to_limits()
	var large_left := camera.position.x
	camera.fit_battlefield_to_view()
	var large_zoom := camera.zoom.x
	assert(small_zoom > large_zoom, "larger battlefields must automatically pull the camera back")
	assert(is_equal_approx(small_zoom, camera.max_zoom), "small battlefield uses the closest safe zoom")
	assert(large_zoom >= camera.min_zoom)
	assert(large_limit_width > small_limit_width, "pan limits must grow with the playable battlefield")
	assert(large_right > large_left, "larger battlefields must permit proportional horizontal panning")
	assert(camera.pan_limit_padding == Vector2.ZERO, "camera must not add fixed off-map pan padding")
	camera.queue_free()
	grid.queue_free()
	await process_frame
	print("[ValidateBattleCameraAutoFit] PASS small=%.3f large=%.3f" % [small_zoom, large_zoom])
	quit()
