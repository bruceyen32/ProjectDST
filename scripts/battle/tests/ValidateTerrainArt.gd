extends SceneTree

const Grid = preload("res://scripts/battle/HexGrid.gd")
const Catalog = preload("res://scripts/battle/TerrainVisualDataLoader.gd")
var failures := 0
var preview_path := "res://assets/terrain/continuous_v4/preview.png"
var preview_hex_size := 52.0
var battle_preview := false

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--battle-preview":
			battle_preview = true
		if arg.begins_with("--preview-path="):
			preview_path = arg.trim_prefix("--preview-path=")
		elif arg.begins_with("--hex-size="):
			preview_hex_size = maxf(1.0, arg.trim_prefix("--hex-size=").to_float())
	if battle_preview:
		var scene = load("res://scenes/battle/FireWaterEncounter.tscn").instantiate()
		root.add_child(scene)
		for frame in range(40):
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(preview_path)
		quit()
		return
	var grid := Grid.new()
	grid.map_radius = 4
	grid.hex_size = preview_hex_size
	grid.elevation_step = roundi(preview_hex_size * 0.7)
	for node_name in ["TileContainer", "HighlightLayer"]:
		var node := Node2D.new()
		node.name = node_name
		grid.add_child(node)
	root.add_child(grid)
	grid.position = Vector2(root.size) * Vector2(0.5, 0.52)
	var ids := ["plains", "brush", "sand", "swamp", "deep_water", "chasm", "wall", "mountain"]
	for cell in grid.get_all_hexes():
		var terrain := "plains"
		if cell.x <= -2:
			terrain = "brush" if cell.y <= 1 else "swamp"
		elif cell.x == -1:
			terrain = "sand" if cell.y <= 0 else "swamp"
		elif cell.x == 0 or (cell.x == 1 and cell.y >= -2 and cell.y <= 0):
			terrain = "deep_water"
		elif cell.x >= 3 and cell.y <= 0:
			terrain = "mountain"
		elif cell.x >= 2 and cell.y >= 2:
			terrain = "chasm"
		elif cell.x >= 1:
			terrain = "wall"
		grid.set_terrain_variant(cell, terrain)
		var height := 0
		if cell.x <= -2 and cell.y <= 0:
			height = 1
		elif cell.x >= 3 and cell.y <= 0:
			height = 2
		grid.set_hex_height(cell, height)
	grid.set_obstacle(Vector2i(2, 0))
	grid.cell_surfaces[Vector2i.ZERO] = "fire"
	for id in ids:
		var visual = Catalog.find_visual(id)
		if visual == null or not visual.has_top_texture():
			push_error("Missing terrain art: " + id)
			failures += 1
	grid.draw_base_map()
	await process_frame
	var textured_count := 0
	var transition_count := 0
	for node in grid.tile_container.get_children():
		if node is Polygon2D and node.texture != null:
			textured_count += 1
		elif node.name == "TerrainTransition":
			transition_count += 1
	if textured_count < grid.get_all_hexes().size() or transition_count == 0:
		push_error("Continuous textures or terrain transitions were not rendered")
		failures += 1
	for step in range(6):
		grid.rotate_projection(1)
		await process_frame
		for cell in grid.get_all_hexes():
			# Elevated neighbors can cover a lower tile's center at this scale.
			# Round-trip checks apply only to visible, unoccluded centers.
			var occluded := false
			for other in grid.get_all_hexes():
				if other != cell and grid._z_tile(other, grid.get_hex_height(other)) > grid._z_tile(cell, grid.get_hex_height(cell)):
					if Geometry2D.is_point_in_polygon(grid.hex_to_world(cell), grid.get_hex_polygon(other)):
						occluded = true
						break
			if occluded:
				continue
			if grid.world_to_hex(grid.hex_to_world(cell)) != cell:
				failures += 1
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(preview_path)
	print("Terrain art validation: %d failures" % failures)
	quit(1 if failures else 0)
