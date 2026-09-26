extends "res://scripts/battle/BaseBattleLevelScene.gd"

const DEFAULT_LEVEL_PATH := "res://resources/levels/magical_space_level_16x16.tres"
const DEFAULT_RETURN_SCENE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"

func _ready() -> void:
	var payload: Dictionary = {}
	if EventBus != null and EventBus.has_method("peek_pending_combat_init_payload"):
		var peeked: Variant = EventBus.peek_pending_combat_init_payload()
		if typeof(peeked) == TYPE_DICTIONARY:
			payload = peeked

	if not payload.is_empty() and typeof(payload.get("area_tile_cache", [])) == TYPE_ARRAY:
		level_config = _build_level_from_cached_tiles(payload)

	super._ready()

	if battle_ui != null and battle_ui.has_method("set_victory_return"):
		var return_scene := String(payload.get("battle_return_scene", DEFAULT_RETURN_SCENE)).strip_edges()
		if return_scene == "":
			return_scene = DEFAULT_RETURN_SCENE
		var return_text := String(payload.get("battle_return_button", "返回遠征準備")).strip_edges()
		if return_text == "":
			return_text = "返回遠征準備"
		battle_ui.set_victory_return(return_scene, return_text)
	if battle_ui != null and battle_ui.has_method("set_defeat_return"):
		var defeat_scene := String(payload.get("battle_defeat_return_scene", "")).strip_edges()
		var defeat_text := String(payload.get("battle_defeat_button", "返回選單")).strip_edges()
		battle_ui.set_defeat_return(defeat_scene, defeat_text)
	if battle_ui != null and battle_ui.has_method("set_debug_force_result_buttons"):
		battle_ui.set_debug_force_result_buttons(bool(payload.get("debug_force_result_buttons", false)))

func _get_default_level_config() -> LevelConfigData:
	return load(DEFAULT_LEVEL_PATH) as LevelConfigData

func _spawn_units_from_config() -> void:
	# Reserve both formations so relocation cannot steal another unit's spawn.
	var reserved := {}
	var spawns: Array = []
	spawns.append_array(level_config.player_spawns)
	spawns.append_array(level_config.enemy_spawns)
	for spawn in spawns:
		if spawn != null:
			reserved[spawn.cell] = true
	for spawn in spawns:
		if spawn == null or _grid().get_cell_surface_id(spawn.cell) in ["", "none"]:
			continue
		var safe := _find_nearby_clean_spawn(spawn.cell, reserved)
		if safe != spawn.cell:
			reserved.erase(spawn.cell)
			spawn.cell = safe
			reserved[safe] = true
	super._spawn_units_from_config()

func _find_nearby_clean_spawn(origin: Vector2i, reserved: Dictionary) -> Vector2i:
	var frontier: Array[Vector2i] = [origin]
	var visited := {origin: true}
	# Keep the original formation region; all-element maps retain valid spawns.
	for depth in range(3):
		var next: Array[Vector2i] = []
		for cell in frontier:
			for neighbor in _grid().get_neighbors(cell):
				if visited.has(neighbor) or not _grid().is_valid_cell(neighbor):
					continue
				if not _grid().can_traverse(cell, neighbor):
					continue
				visited[neighbor] = true
				if not reserved.has(neighbor) and _grid().get_cell_surface_id(neighbor) in ["", "none"]:
					return neighbor
				next.append(neighbor)
		frontier = next
	return origin

func _build_level_from_cached_tiles(payload: Dictionary) -> LevelConfigData:
	var cache_raw: Variant = payload.get("area_tile_cache", [])
	var config := LevelConfigData.new()

	var is_hex: bool = bool(payload.get("hex_mode", false))
	if is_hex:
		var mr: int = int(payload.get("map_radius", 8))
		config.map_radius = mr
		var region := LevelRegionData.new()
		region.from_cell = Vector2i(-mr, -mr)
		region.to_cell = Vector2i(mr, mr)
		region.terrain_variant = "plains"
		config.regions = [region]
	else:
		var size := _parse_size(payload.get("cache_size", Vector2i(13, 13)))
		if size.x < 8 or size.y < 8:
			size = Vector2i(13, 13)
		config.map_size = size
		var region := LevelRegionData.new()
		region.from_cell = Vector2i(0, 0)
		region.to_cell = size - Vector2i.ONE
		region.terrain_variant = "plains"
		config.regions = [region]

	var blocked: Dictionary = {}
	var tiles: Array[LevelTileData] = []
	if typeof(cache_raw) == TYPE_ARRAY:
		for raw in cache_raw:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = raw
			var tile := LevelTileData.new()
			tile.cell = _parse_cell(row.get("cell", null))
			tile.height = clampi(int(row.get("height", 0)), -1, 6)
			tile.surface_id = String(row.get("surface_id", "none"))
			tile.terrain_variant = String(row.get("terrain_variant", "plains"))
			var tile_type := String(row.get("tile_type", "normal"))
			match tile_type:
				"obstacle":
					tile.tile_type = LevelTileData.TileType.OBSTACLE
					blocked[tile.cell] = true
				"ramp":
					tile.tile_type = LevelTileData.TileType.RAMP
					tile.ramp_uphill_dir = _parse_cell(row.get("ramp_uphill_dir", [1, 0]))
				_:
					tile.tile_type = LevelTileData.TileType.NORMAL
			tiles.append(tile)
	config.tiles = tiles
	if String(payload.get("story_encounter_id", "")) == "ch01.first_battle":
		# Every playable cell is authored explicitly; no region overrides needed.
		config.regions = []

	var payload_player_spawns := _build_spawns_from_payload(payload, "player_spawn_cache", blocked, is_hex)
	var payload_enemy_spawns := _build_spawns_from_payload(payload, "enemy_spawn_cache", blocked, is_hex)
	config.player_spawns = payload_player_spawns if not payload_player_spawns.is_empty() else []
	config.enemy_spawns = payload_enemy_spawns if not payload_enemy_spawns.is_empty() else []
	return config

func _build_spawns_from_payload(payload: Dictionary, key: String, blocked: Dictionary, is_hex: bool = false) -> Array[LevelSpawnData]:
	var out: Array[LevelSpawnData] = []
	var raw_rows: Variant = payload.get(key, [])
	if typeof(raw_rows) != TYPE_ARRAY:
		return out
	var used: Dictionary = {}
	for raw in raw_rows:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var unit_id := String(row.get("unit_id", "")).strip_edges()
		if unit_id == "":
			continue
		var cell := _parse_cell(row.get("cell", null))
		if not is_hex and not _in_bounds_iso(cell, _parse_size(payload.get("cache_size", Vector2i(13, 13)))):
			continue
		if blocked.has(cell) or used.has(cell):
			continue
		var spawn := LevelSpawnData.new()
		spawn.unit_id = unit_id
		spawn.cell = cell
		used[cell] = true
		out.append(spawn)
	return out

func _build_player_spawns(size: Vector2i, blocked: Dictionary) -> Array[LevelSpawnData]:
	var out: Array[LevelSpawnData] = []
	var ids: Array[String] = ["player_warrior", "player_mage", "player_cleric", "player_rogue"]
	var payload: Dictionary = {}
	if EventBus != null and EventBus.has_method("peek_pending_combat_init_payload"):
		var peeked: Variant = EventBus.peek_pending_combat_init_payload()
		if typeof(peeked) == TYPE_DICTIONARY:
			payload = peeked
	var raw_ids: Variant = payload.get("player_unit_ids", null)
	if typeof(raw_ids) == TYPE_ARRAY:
		var temp: Array[String] = []
		for v in raw_ids:
			var id := String(v).strip_edges()
			if id != "":
				temp.append(id)
		if not temp.is_empty():
			ids = temp
	var cx: int = int(size.x * 0.5)
	var base := [
		Vector2i(cx - 1, size.y - 3),
		Vector2i(cx, size.y - 3),
		Vector2i(cx + 1, size.y - 3),
		Vector2i(cx, size.y - 2),
	]
	var used: Dictionary = {}
	for i in range(ids.size()):
		var spawn := LevelSpawnData.new()
		spawn.unit_id = ids[i]
		spawn.cell = _find_nearest_walkable(base[i], size, blocked, used)
		used[spawn.cell] = true
		out.append(spawn)
	return out

func _build_enemy_spawns(size: Vector2i, blocked: Dictionary, payload: Dictionary) -> Array[LevelSpawnData]:
	var out: Array[LevelSpawnData] = []
	var ids: Array[String] = ["enemy_warrior", "enemy_archer_fast", "enemy_archer_scout"]
	var cx: int = int(size.x * 0.5)
	var raw_ids: Variant = payload.get("enemy_unit_ids", null)
	if typeof(raw_ids) == TYPE_ARRAY:
		var temp: Array[String] = []
		for v in raw_ids:
			var id := String(v).strip_edges()
			if id != "":
				temp.append(id)
		if not temp.is_empty():
			ids = temp

	var base := [
		Vector2i(cx - 1, 2),
		Vector2i(cx, 2),
		Vector2i(cx + 1, 2),
		Vector2i(cx - 2, 3),
		Vector2i(cx + 2, 3),
	]
	var used: Dictionary = {}
	for i in range(mini(ids.size(), base.size())):
		var spawn := LevelSpawnData.new()
		spawn.unit_id = ids[i]
		spawn.cell = _find_nearest_walkable(base[i], size, blocked, used)
		used[spawn.cell] = true
		out.append(spawn)
	return out

func _find_nearest_walkable(center: Vector2i, size: Vector2i, blocked: Dictionary, used: Dictionary) -> Vector2i:
	if _in_bounds_iso(center, size) and not blocked.has(center) and not used.has(center):
		return center
	for r in range(1, 7):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var p := center + Vector2i(dx, dy)
				if not _in_bounds_iso(p, size):
					continue
				if blocked.has(p) or used.has(p):
					continue
				return p
	return Vector2i(clampi(center.x, 0, size.x - 1), clampi(center.y, 0, size.y - 1))

func _parse_size(raw: Variant) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		return Vector2i(int(d.get("x", 0)), int(d.get("y", 0)))
	return Vector2i.ZERO

func _parse_cell(raw: Variant) -> Vector2i:
	if typeof(raw) == TYPE_VECTOR2I:
		return raw
	if typeof(raw) == TYPE_ARRAY:
		var arr: Array = raw
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	if typeof(raw) == TYPE_DICTIONARY:
		var d: Dictionary = raw
		return Vector2i(int(d.get("x", -1)), int(d.get("y", -1)))
	return Vector2i(-1, -1)

func _in_bounds_iso(cell: Vector2i, size: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size.x and cell.y < size.y
