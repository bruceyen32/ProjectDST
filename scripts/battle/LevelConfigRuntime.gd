class_name LevelConfigRuntime
extends RefCounted

const SURFACE_NONE := "none"
const LOG_PREFIX := "[LevelConfigRuntime]"

static func apply_to_grid(iso_grid, level_config: LevelConfigData) -> void:
	if iso_grid == null or level_config == null:
		return

	iso_grid.reset_level_layout()
	iso_grid.map_width = maxi(1, level_config.map_size.x)
	iso_grid.map_height = maxi(1, level_config.map_size.y)

	# Apply base_height as the starting height for all cells before tile overrides.
	var base_h: int = clampi(level_config.base_height, -1, 6)
	if base_h != 0:
		for x in range(iso_grid.map_width):
			for y in range(iso_grid.map_height):
				iso_grid.set_cell_height(Vector2i(x, y), base_h)

	var resolved := _resolve_tiles(level_config)
	var tiles_by_cell: Dictionary = resolved.get("tiles_by_cell", {})
	var ordered_cells: Array[Vector2i] = resolved.get("ordered_cells", [])

	# Pass 1: apply height/surface to final resolved tiles.
	for cell in ordered_cells:
		var tile: LevelTileData = tiles_by_cell.get(cell, null)
		_apply_tile_base(iso_grid, tile)

	# Pass 2: apply obstacles from final resolved tile type only.
	for cell in ordered_cells:
		var tile: LevelTileData = tiles_by_cell.get(cell, null)
		if tile != null and tile.tile_type == LevelTileData.TileType.OBSTACLE:
			iso_grid.set_obstacle(cell)

	# Pass 3: apply ramps sorted by terrain height (ascending) so that
	# lower ramps are registered before chained higher ramps are validated.
	var ramp_tiles: Array[LevelTileData] = []
	for cell in ordered_cells:
		var tile: LevelTileData = tiles_by_cell.get(cell, null)
		if tile != null and tile.tile_type == LevelTileData.TileType.RAMP:
			ramp_tiles.append(tile)
	ramp_tiles.sort_custom(func(a, b): return iso_grid.get_cell_height(a.cell) < iso_grid.get_cell_height(b.cell))
	for tile in ramp_tiles:
		_apply_ramp_only(iso_grid, tile)

	# Pass 4: apply prop objects onto the grid.
	for obj in level_config.objects:
		if obj != null and iso_grid.is_valid_cell(obj.cell):
			iso_grid.set_cell_object(obj.cell, obj.object_type)

static func _apply_tile_base(iso_grid, tile: LevelTileData) -> void:
	if tile == null:
		return
	if not iso_grid.is_valid_cell(tile.cell):
		return

	var clamped_height = clampi(tile.height, -1, 6)
	iso_grid.set_cell_height(tile.cell, clamped_height)
	var terrain_variant = tile.terrain_variant
	if terrain_variant.is_empty():
		terrain_variant = "wall" if tile.tile_type == LevelTileData.TileType.OBSTACLE else "plains"
	iso_grid.set_cell_terrain_variant(tile.cell, terrain_variant)

	if tile.surface_id.is_empty() or tile.surface_id == SURFACE_NONE:
		iso_grid.clear_cell_surface(tile.cell)
	else:
		iso_grid.set_cell_surface(tile.cell, tile.surface_id)


static func _resolve_tiles(level_config: LevelConfigData) -> Dictionary:
	var map_size = level_config.map_size
	var tiles_by_cell: Dictionary = {}
	var source_by_cell: Dictionary = {}
	var ordered_cells: Array[Vector2i] = []

	for i in range(level_config.regions.size()):
		var region: LevelRegionData = level_config.regions[i]
		if region == null:
			continue
		var min_x = mini(region.from_cell.x, region.to_cell.x)
		var max_x = maxi(region.from_cell.x, region.to_cell.x)
		var min_y = mini(region.from_cell.y, region.to_cell.y)
		var max_y = maxi(region.from_cell.y, region.to_cell.y)
		for x in range(min_x, max_x + 1):
			for y in range(min_y, max_y + 1):
				var tile := LevelTileData.new()
				tile.cell = Vector2i(x, y)
				tile.tile_type = region.tile_type
				tile.height = region.height
				tile.surface_id = region.surface_id
				tile.terrain_variant = region.terrain_variant
				if tile.terrain_variant.is_empty():
					tile.terrain_variant = "wall" if tile.tile_type == LevelTileData.TileType.OBSTACLE else "plains"
				tile.ramp_uphill_dir = region.ramp_uphill_dir
				_register_tile_override(
					tile,
					"region[%d]" % i,
					false,
					map_size,
					tiles_by_cell,
					source_by_cell,
					ordered_cells
				)

	for i in range(level_config.tiles.size()):
		var tile: LevelTileData = level_config.tiles[i]
		_register_tile_override(
			tile,
			"tile[%d]" % i,
			true,
			map_size,
			tiles_by_cell,
			source_by_cell,
			ordered_cells
		)

	return {
		"tiles_by_cell": tiles_by_cell,
		"ordered_cells": ordered_cells,
	}

static func _register_tile_override(
		tile: LevelTileData,
		source_label: String,
		is_explicit_tile: bool,
		map_size: Vector2i,
		tiles_by_cell: Dictionary,
		source_by_cell: Dictionary,
		ordered_cells: Array[Vector2i]
	) -> void:
	if tile == null:
		return
	if not _is_cell_within_map(tile.cell, map_size):
		push_warning("%s Ignored %s at out-of-bounds cell %s" % [LOG_PREFIX, source_label, str(tile.cell)])
		return

	if tiles_by_cell.has(tile.cell):
		var prev_source = String(source_by_cell.get(tile.cell, "unknown"))
		if is_explicit_tile:
			push_warning(
				"%s %s overrides %s at cell %s. before={%s} after={%s}" % [
					LOG_PREFIX,
					source_label,
					prev_source,
					str(tile.cell),
					_describe_tile(tiles_by_cell[tile.cell]),
					_describe_tile(tile),
				]
			)
	else:
		ordered_cells.append(tile.cell)

	tiles_by_cell[tile.cell] = tile
	source_by_cell[tile.cell] = source_label

static func _is_cell_within_map(cell: Vector2i, map_size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map_size.x and cell.y < map_size.y

static func _describe_tile(tile: LevelTileData) -> String:
	if tile == null:
		return "null"
	return "type=%d,height=%d,surface=%s,terrain=%s,ramp=%s" % [
		tile.tile_type,
		tile.height,
		tile.surface_id,
		tile.terrain_variant,
		str(tile.ramp_uphill_dir),
	]

static func _apply_ramp_only(iso_grid, tile: LevelTileData) -> void:
	if tile == null:
		return
	if tile.tile_type != LevelTileData.TileType.RAMP:
		return
	if not iso_grid.is_valid_cell(tile.cell):
		return
	if abs(tile.ramp_uphill_dir.x) + abs(tile.ramp_uphill_dir.y) != 1:
		return
	iso_grid.set_ramp_cell(tile.cell, tile.ramp_uphill_dir)

# ═══════════════════════════════════════════════════════════════
#  Hex Grid applier
# ═══════════════════════════════════════════════════════════════

static func apply_to_hex_grid(hex_grid, level_config: LevelConfigData) -> void:
	if hex_grid == null or level_config == null:
		return

	hex_grid.reset_level_layout()

	var mr := level_config.map_radius
	if mr <= 0:
		mr = maxi(1, ceili(max(level_config.map_size.x, level_config.map_size.y) / 2.0))
	hex_grid.map_radius = mr

	var base_h: int = clampi(level_config.base_height, -1, 6)
	var hexes = hex_grid.get_all_hexes()
	if base_h != 0:
		for hex in hexes:
			hex_grid.set_hex_height(hex, base_h)

	var resolved := _resolve_tiles_hex(hex_grid, level_config)
	var tiles_by_cell: Dictionary = resolved.get("tiles_by_cell", {})
	var ordered_cells: Array[Vector2i] = resolved.get("ordered_cells", [])

	for cell in ordered_cells:
		var tile: LevelTileData = tiles_by_cell.get(cell, null)
		_apply_tile_base_hex(hex_grid, tile)

	for cell in ordered_cells:
		var tile: LevelTileData = tiles_by_cell.get(cell, null)
		if tile != null and tile.tile_type == LevelTileData.TileType.OBSTACLE:
			hex_grid.set_obstacle(cell)

	for obj in level_config.objects:
		if obj != null and hex_grid.is_valid_hex(obj.cell):
			hex_grid.set_cell_object(obj.cell, obj.object_type)

static func _resolve_tiles_hex(hex_grid, level_config: LevelConfigData) -> Dictionary:
	var tiles_by_cell: Dictionary = {}
	var source_by_cell: Dictionary = {}
	var ordered_cells: Array[Vector2i] = []

	for i in range(level_config.regions.size()):
		var region: LevelRegionData = level_config.regions[i]
		if region == null:
			continue
		var min_x = mini(region.from_cell.x, region.to_cell.x)
		var max_x = maxi(region.from_cell.x, region.to_cell.x)
		var min_y = mini(region.from_cell.y, region.to_cell.y)
		var max_y = maxi(region.from_cell.y, region.to_cell.y)
		for x in range(min_x, max_x + 1):
			for y in range(min_y, max_y + 1):
				var hex = Vector2i(x, y)
				if not hex_grid.is_valid_hex(hex):
					continue
				var tile := LevelTileData.new()
				tile.cell = hex
				tile.tile_type = region.tile_type
				tile.height = region.height
				tile.surface_id = region.surface_id
				tile.terrain_variant = region.terrain_variant
				if tile.terrain_variant.is_empty():
					tile.terrain_variant = "wall" if tile.tile_type == LevelTileData.TileType.OBSTACLE else "plains"
				tile.ramp_uphill_dir = region.ramp_uphill_dir
				_register_tile_override_hex(
					tile, "region[%d]" % i, false,
					hex_grid, tiles_by_cell, source_by_cell, ordered_cells
				)

	for i in range(level_config.tiles.size()):
		var tile: LevelTileData = level_config.tiles[i]
		_register_tile_override_hex(
			tile, "tile[%d]" % i, true,
			hex_grid, tiles_by_cell, source_by_cell, ordered_cells
		)

	return {
		"tiles_by_cell": tiles_by_cell,
		"ordered_cells": ordered_cells,
	}

static func _register_tile_override_hex(
		tile: LevelTileData,
		source_label: String,
		is_explicit_tile: bool,
		hex_grid,
		tiles_by_cell: Dictionary,
		source_by_cell: Dictionary,
		ordered_cells: Array[Vector2i]
	) -> void:
	if tile == null:
		return
	if not hex_grid.is_valid_hex(tile.cell):
		push_warning("%s Ignored %s at out-of-bounds hex %s" % [LOG_PREFIX, source_label, str(tile.cell)])
		return

	if tiles_by_cell.has(tile.cell):
		var prev_source = String(source_by_cell.get(tile.cell, "unknown"))
		if is_explicit_tile:
			push_warning("%s %s overrides %s at hex %s" % [LOG_PREFIX, source_label, prev_source, str(tile.cell)])
	else:
		ordered_cells.append(tile.cell)

	tiles_by_cell[tile.cell] = tile
	source_by_cell[tile.cell] = source_label

static func _apply_tile_base_hex(hex_grid, tile: LevelTileData) -> void:
	if tile == null:
		return
	if not hex_grid.is_valid_hex(tile.cell):
		return

	var clamped_height = clampi(tile.height, -1, 6)
	hex_grid.set_hex_height(tile.cell, clamped_height)
	var terrain_variant = tile.terrain_variant
	if terrain_variant.is_empty():
		terrain_variant = "wall" if tile.tile_type == LevelTileData.TileType.OBSTACLE else "plains"
	hex_grid.set_terrain_variant(tile.cell, terrain_variant)

	if tile.surface_id.is_empty() or tile.surface_id == SURFACE_NONE:
		hex_grid.clear_cell_surface(tile.cell)
	else:
		hex_grid.set_cell_surface(tile.cell, tile.surface_id)
