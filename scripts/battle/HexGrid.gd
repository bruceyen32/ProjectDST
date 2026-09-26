class_name HexGrid
extends Node2D

const TerrainVisualDataLoader = preload("res://scripts/battle/TerrainVisualDataLoader.gd")
const SurfaceVisualDataLoader = preload("res://scripts/battle/SurfaceVisualDataLoader.gd")
const SurfaceLoopSprite = preload("res://scripts/battle/SurfaceLoopSprite.gd")
const GridDepthScript = preload("res://scripts/battle/GridDepth.gd")
const BattleBackdrop = preload("res://scripts/battle/BattleBackdrop.gd")

signal projection_rotated(steps: int)

@onready var tile_container: Node2D = $TileContainer
@onready var highlight_layer: Node2D = $HighlightLayer

@export var hex_size: float = 20.0
@export var map_radius: int = 5
@export var elevation_step: int = 14
@export_group("Battle Art")
@export var background_texture: Texture2D = preload("res://assets/terrain/ai_v1/background.png")
@export var show_background: bool = true
@export var use_continuous_terrain_art: bool = true
## Approximate world-space width covered by one source texture before repeating.
@export_range(80.0, 1024.0, 1.0) var terrain_art_world_size: float = 300.0
@export var show_sparse_decorations: bool = false
@export_range(0.0, 1.0) var terrain_transition_strength: float = 0.36
@export_range(0.5, 2.0, 0.05) var grid_line_width: float = 1.0
@export var grid_line_color: Color = Color(0.035, 0.045, 0.05, 0.48)

@export_group("Decorative Forest Boundary")
## Visual-only cells outside map_radius. They never enter gameplay queries.
@export var show_forest_boundary_tiles: bool = true
@export_range(1, 10, 1) var forest_boundary_rings: int = 4
@export var forest_boundary_ground_terrain: String = "brush"
@export var forest_boundary_ground_modulate: Color = Color(0.72, 0.78, 0.70, 1.0)
@export var forest_boundary_empty_modulate: Color = Color(0.40, 0.45, 0.40, 1.0)
@export var forest_boundary_grid_color: Color = Color(0.035, 0.045, 0.05, 0.22)
## Replaces parts of the playable edge with forest boundary cells. Deeper layers
## can only grow from an existing outer intrusion, producing connected notches.
## The selection is deterministic for a given seed and is configured once per level.
@export var forest_intrusion_enabled: bool = true
@export_range(0.0, 0.65, 0.01) var forest_intrusion_chance: float = 0.42
@export_range(1, 3, 1) var forest_intrusion_max_depth: int = 3
## Multiplied into the chance for every additional step toward the map centre.
@export_range(0.1, 0.9, 0.05) var forest_intrusion_depth_falloff: float = 0.75
## Spawn cells and this many surrounding rings are protected from an intrusion.
@export_range(0, 2, 1) var forest_intrusion_spawn_clearance: int = 1
## Uses a three-color hex lattice so tree cells stay evenly separated.
@export_range(0.0, 0.33, 0.01) var forest_tree_density: float = 0.30
@export_range(40.0, 140.0, 1.0) var forest_tree_height: float = 80.0
@export var forest_tree_modulate: Color = Color(0.64, 0.72, 0.66, 1.0)
## Trees on the camera-facing edge become translucent so they frame rather than hide combat.
@export_range(0.1, 1.0, 0.05) var forest_front_tree_alpha: float = 0.68
@export var forest_boundary_seed: int = 7319
@export var forest_tree_textures: Array[Texture2D] = [
	preload("res://assets/terrain/forest_boundary_v1/forest_cluster_01.png"),
	preload("res://assets/terrain/forest_boundary_v1/forest_cluster_02.png"),
	preload("res://assets/terrain/forest_boundary_v1/forest_cluster_03.png"),
	preload("res://assets/terrain/forest_boundary_v1/forest_cluster_04.png"),
]

const SQRT3 := 1.7320508
const HALF_SQRT3 := 0.8660254
const ISO_SQUISH := 0.6

const TERRAIN_PLAINS := "plains"
const TERRAIN_BRUSH := "brush"
const TERRAIN_SAND := "sand"
const TERRAIN_SWAMP := "swamp"
const TERRAIN_DEEP_WATER := "deep_water"
const TERRAIN_CHASM := "chasm"
const TERRAIN_WALL := "wall"
const TERRAIN_MOUNTAIN := "mountain"
const SURFACE_NONE := "none"

const DIRS: Array[Vector2i] = [
	# 平頂六角格投影後的螢幕方向：SE, S, SW, NW, N, NE。
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1),
]

static func snap_to_hex_dir(dir: Vector2i) -> Vector2i:
	if dir == Vector2i.ZERO:
		return Vector2i(0, -1)
	for d in DIRS:
		if d == dir:
			return dir
	var best_dot: float = -INF
	var best: Vector2i = DIRS[0]
	for d in DIRS:
		var dv := _dir_to_screen(d).normalized()
		var sv := _dir_to_screen(dir).normalized()
		var dot = sv.dot(dv)
		if dot > best_dot:
			best_dot = dot
			best = d
	return best

static func _dir_to_screen(d: Vector2i) -> Vector2:
	return Vector2(
		1.5 * float(d.x),
		(HALF_SQRT3 * float(d.x) + SQRT3 * float(d.y)) * ISO_SQUISH
	)

static func _hex_facing_to_screen(hex_dir: Vector2i, hex_size_val: float) -> Vector2:
	return ground_plane_to_screen(_hex_facing_to_ground_plane(hex_dir, hex_size_val))

static func _hex_facing_to_ground_plane(hex_dir: Vector2i, hex_size_val: float) -> Vector2:
	return Vector2(
		hex_size_val * 1.5 * float(hex_dir.x),
		hex_size_val * (HALF_SQRT3 * float(hex_dir.x) + SQRT3 * float(hex_dir.y))
	)

static func ground_plane_to_screen(point: Vector2) -> Vector2:
	return Vector2(point.x, point.y * ISO_SQUISH)

static func rotate_axial(hex: Vector2i, steps: int) -> Vector2i:
	var result := hex
	for _i in range(posmod(steps, 6)):
		result = Vector2i(-result.y, result.x + result.y)
	return result

var terrain_height: Dictionary = {}
var terrain_variant_map: Dictionary = {}
var obstacle_cells: Dictionary = {}
var blocked_cells: Dictionary = {}
var forest_intrusion_cells: Dictionary = {}

var unit_on_cell: Dictionary = {}
var cell_surfaces: Dictionary = {}
var surface_duration_rounds: Dictionary = {}
var surface_expiry_restore_by_cell: Dictionary = {}
var electrified_water_overload_rounds: Dictionary = {}
var temporary_block_cells: Dictionary = {}
var spawned_walls: Dictionary = {}
var object_map: Dictionary = {}
var EventBus = null
var obstacle_layer: Node2D = null
var projection_rotation_steps: int = 0
## True while MapCameraController is presenting the transition between two
## discrete projection steps. Gameplay coordinates already use the destination
## step, so pointer input must wait until the visual catches up.
var projection_rotation_in_progress: bool = false

var _hovered_cell: Vector2i = Vector2i(-999, -999)
var _highlight_polys: Array = []
var _cursor_polys: Array = []
var _move_path_line: Line2D = null

const COLOR_MOVE   := Color(0.2, 0.6, 1.0, 0.5)
const COLOR_ATTACK := Color(1.0, 0.2, 0.2, 0.5)
const COLOR_SKILL  := Color(0.8, 0.2, 1.0, 0.5)
const COLOR_SELECT := Color(1.0, 1.0, 0.0, 0.6)
const COLOR_PATH      := Color(0.2, 1.0, 0.5, 0.4)
const COLOR_CURSOR    := Color(1.0, 1.0, 1.0, 0.3)
const COLOR_MOVE_PREVIEW := Color(0.62, 0.82, 1.0, 0.38)
const COLOR_MOVE_UNREACHABLE := Color(0.0, 0.0, 0.0, 0.3)
const COLOR_ATTACKABLE_ENEMY := Color(1.0, 0.25, 0.25, 0.45)

# Surface catalog — mirrors IsoGrid's surface support.
const SURFACE_WATER: Resource = preload("res://resources/surfaces/surface_water.tres")
const SURFACE_FIRE: Resource = preload("res://resources/surfaces/surface_fire.tres")
const SURFACE_MUD: Resource = preload("res://resources/surfaces/surface_mud.tres")
const SURFACE_OIL: Resource = preload("res://resources/surfaces/surface_oil.tres")
const SURFACE_ICE: Resource = preload("res://resources/surfaces/surface_ice.tres")
const SURFACE_ELECTRIFIED_WATER: Resource = preload("res://resources/surfaces/surface_electrified_water.tres")
const SURFACE_STEAM: Resource = preload("res://resources/surfaces/surface_steam.tres")
const SURFACE_EXPLOSION: Resource = preload("res://resources/surfaces/surface_explosion.tres")
const SURFACE_HOLY: Resource = preload("res://resources/surfaces/surface_holy.tres")
var surface_catalog: Dictionary = {}

func _setup_surface_catalog() -> void:
	_register_surface(SURFACE_WATER)
	_register_surface(SURFACE_FIRE)
	_register_surface(SURFACE_MUD)
	_register_surface(SURFACE_OIL)
	_register_surface(SURFACE_ICE)
	_register_surface(SURFACE_ELECTRIFIED_WATER)
	_register_surface(SURFACE_STEAM)
	_register_surface(SURFACE_EXPLOSION)
	_register_surface(SURFACE_HOLY)

func _register_surface(surface: Resource) -> void:
	if surface != null and "surface_id" in surface:
		surface_catalog[surface.surface_id] = surface

func _ready() -> void:
	if not Engine.is_editor_hint():
		if show_background:
			var backdrop := BattleBackdrop.new()
			backdrop.texture = background_texture
			add_child(backdrop)
		_setup_surface_catalog()
		if not has_node("TileContainer"):
			var tc = Node2D.new()
			tc.name = "TileContainer"
			add_child(tc)
			tile_container = tc

		if not has_node("HighlightLayer"):
			var hl = Node2D.new()
			hl.name = "HighlightLayer"
			add_child(hl)
			highlight_layer = hl

		if not has_node("ObstacleLayer"):
			var layer = Node2D.new()
			layer.name = "ObstacleLayer"
			add_child(layer)
			move_child(layer, highlight_layer.get_index())
		obstacle_layer = $ObstacleLayer

		if has_node("/root/EventBus"):
			EventBus = get_node("/root/EventBus")
			EventBus.tile_highlight_requested.connect(_on_highlight_requested)
			EventBus.tile_highlight_cleared.connect(clear_highlights)
			EventBus.cell_hovered.connect(_on_cell_hovered)

func hex_to_world(hex: Vector2i) -> Vector2:
	var projected_hex := rotate_axial(hex, projection_rotation_steps)
	var x = hex_size * 1.5 * projected_hex.x
	var base_y = hex_size * (HALF_SQRT3 * projected_hex.x + SQRT3 * projected_hex.y)
	var y = base_y * ISO_SQUISH - get_hex_height(hex) * elevation_step
	return Vector2(x, y)

## Continuous counterpart to hex_to_world(), used only by the short Q/E view
## transition. Integer values match the six authoritative projection steps.
func hex_to_world_at_projection_steps(hex: Vector2i, steps: float) -> Vector2:
	var ground_plane := Vector2(
		hex_size * 1.5 * float(hex.x),
		hex_size * (HALF_SQRT3 * float(hex.x) + SQRT3 * float(hex.y))
	)
	ground_plane = ground_plane.rotated(steps * PI / 3.0)
	return Vector2(
		ground_plane.x,
		ground_plane.y * ISO_SQUISH - get_hex_height(hex) * elevation_step
	)

func world_to_hex(world: Vector2) -> Vector2i:
	var nearest: Vector2i = Vector2i.ZERO
	var nearest_dist := INF
	var containing: Vector2i = Vector2i.ZERO
	var containing_found := false
	var containing_z := -2147483648
	var containing_dist := INF
	for hex in get_all_hexes():
		var center := hex_to_world(hex)
		var distance := center.distance_squared_to(world)
		if distance < nearest_dist:
			nearest_dist = distance
			nearest = hex
		if not Geometry2D.is_point_in_polygon(world, get_hex_vertices(center)):
			continue
		var depth := _z_tile(hex, get_hex_height(hex))
		if not containing_found or depth > containing_z or (depth == containing_z and distance < containing_dist):
			containing_found = true
			containing = hex
			containing_z = depth
			containing_dist = distance
	return containing if containing_found else nearest

func rotate_projection(direction: int) -> void:
	if direction == 0:
		return
	projection_rotation_steps = posmod(projection_rotation_steps + signi(direction), 6)
	GridDepthScript.current_hex_projection_steps = projection_rotation_steps
	draw_base_map()
	_reproject_overlay_nodes()
	_reproject_units()
	projection_rotated.emit(projection_rotation_steps)

func refresh_hover_projection(world: Vector2) -> void:
	if _hovered_cell == Vector2i(-999, -999):
		return
	_on_cell_hovered(world_to_hex(world))

func _reproject_overlay_nodes() -> void:
	for poly in _highlight_polys:
		if not is_instance_valid(poly) or not poly.has_meta("projection_cell"):
			continue
		var cell: Vector2i = poly.get_meta("projection_cell")
		poly.polygon = get_hex_polygon(cell)
		poly.z_index = _z_tile(cell, get_hex_height(cell)) + 5
	for line in _cursor_polys:
		if not is_instance_valid(line) or not line.has_meta("projection_cell"):
			continue
		var cell: Vector2i = line.get_meta("projection_cell")
		line.points = get_hex_polygon(cell)
		line.z_index = _z_tile(cell, get_hex_height(cell)) + 1
	if _move_path_line != null and is_instance_valid(_move_path_line) and _move_path_line.has_meta("projection_cells"):
		var cells: Array = _move_path_line.get_meta("projection_cells")
		var points := PackedVector2Array()
		var max_z := 0
		for cell_variant in cells:
			var cell: Vector2i = cell_variant
			points.append(hex_to_world(cell))
			max_z = maxi(max_z, _z_tile(cell, get_hex_height(cell)))
		_move_path_line.points = points
		_move_path_line.z_index = max_z + 10

func _reproject_units() -> void:
	for cell_variant in unit_on_cell.keys():
		var cell: Vector2i = cell_variant
		var unit = unit_on_cell.get(cell)
		if unit == null or not is_instance_valid(unit):
			continue
		unit.position = hex_to_world(cell)
		if unit.has_method("refresh_hex_projection"):
			unit.refresh_hex_projection(projection_rotation_steps)

func get_hex_vertices(center: Vector2) -> PackedVector2Array:
	var verts: PackedVector2Array = []
	for i in range(6):
		var angle = deg_to_rad(60.0 * i)
		var vx = hex_size * cos(angle)
		var vy = hex_size * sin(angle) * ISO_SQUISH
		verts.append(center + Vector2(vx, vy))
	return verts

func get_hex_polygon(hex: Vector2i) -> PackedVector2Array:
	return get_hex_vertices(hex_to_world(hex))

func get_neighbors(hex: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for d in DIRS:
		var n = hex + d
		if is_valid_hex(n):
			result.append(n)
	return result

func get_all_hexes() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for q in range(-map_radius, map_radius + 1):
		var r1 = maxi(-map_radius, -q - map_radius)
		var r2 = mini(map_radius, -q + map_radius)
		for r in range(r1, r2 + 1):
			result.append(Vector2i(q, r))
	return result

func is_valid_hex(hex: Vector2i) -> bool:
	return abs(hex.x) + abs(hex.y) + abs(-hex.x - hex.y) <= map_radius * 2

func get_hex_height(hex: Vector2i) -> int:
	if not is_valid_hex(hex):
		return 0
	return int(terrain_height.get(hex, 0))

func set_hex_height(hex: Vector2i, height: int) -> void:
	if is_valid_hex(hex):
		terrain_height[hex] = clampi(height, -1, 6)

func get_terrain_variant(hex: Vector2i) -> String:
	if not is_valid_hex(hex):
		return TERRAIN_PLAINS
	return String(terrain_variant_map.get(hex, TERRAIN_PLAINS))

func set_terrain_variant(hex: Vector2i, variant: String) -> void:
	if is_valid_hex(hex):
		terrain_variant_map[hex] = variant

func is_obstacle(hex: Vector2i) -> bool:
	return obstacle_cells.has(hex)

func set_obstacle(hex: Vector2i) -> void:
	if is_valid_hex(hex):
		obstacle_cells[hex] = true
		blocked_cells[hex] = true

func remove_obstacle(hex: Vector2i, redraw: bool = true) -> void:
	obstacle_cells.erase(hex)
	if forest_intrusion_cells.has(hex) or unit_on_cell.has(hex):
		blocked_cells[hex] = true
	else:
		blocked_cells.erase(hex)
	if redraw:
		draw_base_map()

func is_walkable(hex: Vector2i) -> bool:
	if not is_valid_hex(hex):
		return false
	if obstacle_cells.has(hex):
		return false
	if blocked_cells.has(hex):
		return false
	var v = get_terrain_variant(hex)
	if v == TERRAIN_DEEP_WATER or v == TERRAIN_CHASM:
		return false
	return true

func _get_base_terrain_color(variant: String, is_even: bool) -> Color:
	# 優先 terrain visual catalog 的 fallback_color；無資料時用內建色
	var visual = TerrainVisualDataLoader.find_visual(variant)
	if visual != null:
		var c: Color = visual.fallback_color
		if is_even and visual.use_checker_tint:
			return c.lightened(0.04)
		return c
	match variant:
		TERRAIN_BRUSH:
			return Color(0.18, 0.37, 0.20, 1.0)
		TERRAIN_SAND:
			return Color(0.45, 0.39, 0.22, 1.0)
		TERRAIN_SWAMP:
			return Color(0.22, 0.26, 0.14, 1.0)
		TERRAIN_DEEP_WATER:
			return Color(0.13, 0.27, 0.43, 1.0)
		TERRAIN_CHASM:
			return Color(0.05, 0.05, 0.08, 1.0)
		TERRAIN_WALL:
			return Color(0.37, 0.39, 0.42, 1.0)
		TERRAIN_MOUNTAIN:
			return Color(0.28, 0.30, 0.27, 1.0)
		_:
			return Color(0.22, 0.31, 0.20, 1.0)

func draw_base_map() -> void:
	for child in tile_container.get_children():
		child.queue_free()

	_draw_forest_boundary_tiles()

	var hexes = get_all_hexes()
	var forest_visual = TerrainVisualDataLoader.find_visual(forest_boundary_ground_terrain)
	var forest_front_y := _get_forest_front_y()
	for hex in hexes:
		var h = get_hex_height(hex)
		var center = hex_to_world(hex)
		var verts = get_hex_vertices(center)
		var is_forest_intrusion := is_forest_intrusion_cell(hex)
		var has_forest_tree := has_forest_boundary_tree(hex) if is_forest_intrusion else false
		var surface_visual = SurfaceVisualDataLoader.find_visual(get_cell_surface_id(hex)) if not is_forest_intrusion else null

		var is_even = (hex.x + hex.y) % 2 == 0
		var color = _get_base_terrain_color(forest_boundary_ground_terrain, false).darkened(0.08) if is_forest_intrusion else _get_base_terrain_color(get_terrain_variant(hex), is_even)
		if is_forest_intrusion:
			color = forest_boundary_ground_modulate if has_forest_tree else forest_boundary_empty_modulate
		elif is_obstacle(hex):
			color = Color(0.55, 0.55, 0.60, 1.0)
		else:
			var surface = get_cell_surface_data(hex)
			if surface != null:
				color = _blend_surface_base_tint(color, surface, surface_visual)
		color = color.lightened(h * 0.06)
		color.a = 1.0

		var poly = Polygon2D.new()
		poly.position = Vector2.ZERO
		poly.polygon = verts
		poly.color = color
		var visual = forest_visual if is_forest_intrusion else TerrainVisualDataLoader.find_visual(get_terrain_variant(hex))
		if visual != null:
			_apply_top_art(poly, visual.pick_top_texture(hex), center, hex)
			if poly.texture != null:
				poly.color = visual.modulate.lightened(maxi(h, 0) * 0.025)
				var art_surface = get_cell_surface_data(hex)
				if art_surface != null and not is_forest_intrusion:
					poly.color = _blend_surface_base_tint(poly.color, art_surface, surface_visual)
					poly.color.a = 1.0
				elif is_forest_intrusion:
					poly.color = forest_boundary_ground_modulate if has_forest_tree else forest_boundary_empty_modulate
		poly.z_index = _z_tile(hex, h)
		if is_forest_intrusion:
			poly.set_meta("forest_intrusion_cell", hex)
		tile_container.add_child(poly)
		if surface_visual != null:
			_add_surface_visual(hex, center, verts, h, surface_visual)
		if show_sparse_decorations and not is_forest_intrusion:
			_add_ground_decoration(poly, hex, visual, center)

		var line = Line2D.new()
		line.position = Vector2.ZERO
		line.points = verts
		line.closed = true
		line.width = grid_line_width
		line.default_color = forest_boundary_grid_color if is_forest_intrusion else grid_line_color
		line.antialiased = false
		# Transition bands are +1; grid lines stay crisp above them while
		# remaining below objects (+3), highlights (+5), and units (+10).
		line.z_index = _z_tile(hex, h) + 2
		tile_container.add_child(line)
		if is_forest_intrusion and has_forest_tree:
			_add_forest_boundary_tree(hex, center, forest_front_y)

	_draw_terrain_transitions()
	_draw_height_faces()
	_draw_obstacles()

func _draw_height_faces() -> void:
	var hexes = get_all_hexes()
	for hex in hexes:
		var h = get_hex_height(hex)
		var center = hex_to_world(hex)
		var verts = get_hex_vertices(center)

		for i in range(6):
			var n = hex + DIRS[i]
			var edge_idx := posmod(i + projection_rotation_steps, 6)
			var nh: int
			if not is_valid_hex(n):
				if _is_forest_boundary_hex(n):
					nh = 0
				else:
					_draw_perimeter_wall(hex, h, verts, edge_idx)
					continue
			else:
				nh = get_hex_height(n)
			if h <= nh:
				continue

			var p1 = verts[edge_idx]
			var p2 = verts[(edge_idx + 1) % 6]
			var depth = float(h - nh) * elevation_step
			var wall_quad = PackedVector2Array([
				p1, p2,
				p2 + Vector2(0, depth),
				p1 + Vector2(0, depth),
			])

			var face = Polygon2D.new()
			face.polygon = wall_quad
			var base_color = _get_base_terrain_color(get_terrain_variant(hex), false)
			var surface = get_cell_surface_data(hex)
			if surface != null:
				base_color = base_color.lerp(surface.tint, clampf(surface.tint.a, 0.0, 1.0))
			face.color = _cliff_color(base_color, edge_idx)
			_apply_edge_art(face, hex)
			# A cliff face is sorted by its lower edge.  Sorting it from the
			# elevated top makes tall (especially 3-level) walls jump in front
			# of units that are standing on the plateau.
			var wall_z = _z_tile(n, nh)
			face.z_index = wall_z
			tile_container.add_child(face)
			_add_cliff_details(p1, p2, depth, wall_z, base_color, _decoration_hash(hex) + edge_idx)

			for v in [p1, p2]:
				var vl = Line2D.new()
				vl.position = Vector2.ZERO
				vl.points = PackedVector2Array([v, v + Vector2(0, depth)])
				vl.width = maxf(0.8, grid_line_width * 0.9)
				vl.default_color = Color(grid_line_color.r, grid_line_color.g, grid_line_color.b, grid_line_color.a * 0.9)
				vl.antialiased = false
				vl.z_index = wall_z
				tile_container.add_child(vl)

func _draw_perimeter_wall(hex: Vector2i, h: int, verts: PackedVector2Array, edge_idx: int) -> void:
	var p1 = verts[edge_idx]
	var p2 = verts[(edge_idx + 1) % 6]
	var depth = (h + 1) * elevation_step
	var wall_quad = PackedVector2Array([
		p1, p2,
		p2 + Vector2(0, depth),
		p1 + Vector2(0, depth),
	])

	var face = Polygon2D.new()
	face.polygon = wall_quad
	var base_color = _get_base_terrain_color(get_terrain_variant(hex), false)
	face.color = _cliff_color(base_color, edge_idx)
	_apply_edge_art(face, hex)
	var wall_z = _z_tile(hex, h) - 1
	face.z_index = wall_z
	tile_container.add_child(face)
	_add_cliff_details(p1, p2, depth, wall_z, base_color, _decoration_hash(hex) + edge_idx)

	for v in [p1, p2]:
		var vl = Line2D.new()
		vl.position = Vector2.ZERO
		vl.points = PackedVector2Array([v, v + Vector2(0, depth)])
		vl.width = maxf(0.8, grid_line_width * 0.9)
		vl.default_color = Color(grid_line_color.r, grid_line_color.g, grid_line_color.b, grid_line_color.a * 0.9)
		vl.antialiased = false
		vl.z_index = wall_z
		tile_container.add_child(vl)

func _draw_obstacles() -> void:
	for hex in obstacle_cells.keys():
		_render_obstacle(hex)

func _hex_radius_distance(cell: Vector2i) -> int:
	return (absi(cell.x) + absi(cell.y) + absi(-cell.x - cell.y)) / 2

func _get_hexes_in_radius(radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for q in range(-radius, radius + 1):
		var r1 := maxi(-radius, -q - radius)
		var r2 := mini(radius, -q + radius)
		for r in range(r1, r2 + 1):
			result.append(Vector2i(q, r))
	return result

func _is_forest_boundary_hex(cell: Vector2i) -> bool:
	if not show_forest_boundary_tiles or forest_boundary_rings <= 0:
		return false
	var distance := _hex_radius_distance(cell)
	return distance > map_radius and distance <= map_radius + forest_boundary_rings

func is_forest_intrusion_cell(cell: Vector2i) -> bool:
	return forest_intrusion_cells.has(cell)

func _is_forest_decorative_cell(cell: Vector2i) -> bool:
	return _is_forest_boundary_hex(cell) or is_forest_intrusion_cell(cell)

## Chooses the inward forest edge after level terrain and spawn points are known.
## Calling this again deliberately rerolls from the same deterministic seed rather
## than allowing redraws or projection rotation to change the playable footprint.
func configure_forest_intrusions(reserved_cells: Array = []) -> void:
	for old_cell in forest_intrusion_cells.keys():
		if not obstacle_cells.has(old_cell) and not unit_on_cell.has(old_cell):
			blocked_cells.erase(old_cell)
	forest_intrusion_cells.clear()
	if not show_forest_boundary_tiles or not forest_intrusion_enabled or forest_intrusion_chance <= 0.0:
		return

	var protected: Dictionary = {}
	for reserved in reserved_cells:
		if not reserved is Vector2i:
			continue
		protected[reserved] = true
		var frontier: Array[Vector2i] = [reserved]
		for _ring in range(forest_intrusion_spawn_clearance):
			var next_frontier: Array[Vector2i] = []
			for origin in frontier:
				for direction in DIRS:
					var neighbor := origin + direction
					if not protected.has(neighbor):
						protected[neighbor] = true
						next_frontier.append(neighbor)
			frontier = next_frontier

	var max_depth := mini(forest_intrusion_max_depth, map_radius)
	for depth in range(1, max_depth + 1):
		var target_radius := map_radius - depth + 1
		var depth_chance := forest_intrusion_chance * pow(forest_intrusion_depth_falloff, depth - 1)
		for cell in get_all_hexes():
			if _hex_radius_distance(cell) != target_radius or protected.has(cell):
				continue
			if obstacle_cells.has(cell) or unit_on_cell.has(cell):
				continue
			var terrain := get_terrain_variant(cell)
			if terrain == TERRAIN_DEEP_WATER or terrain == TERRAIN_CHASM:
				continue
			if depth > 1 and not _has_outward_forest_intrusion_neighbor(cell):
				continue
			var salt := Vector2i(-211 + depth * 67, 137 - depth * 43)
			var sample := float(_boundary_hash(cell + salt) % 10000) / 10000.0
			if sample < depth_chance:
				forest_intrusion_cells[cell] = true
				blocked_cells[cell] = true

func _has_outward_forest_intrusion_neighbor(cell: Vector2i) -> bool:
	var radius := _hex_radius_distance(cell)
	for direction in DIRS:
		var neighbor := cell + direction
		if _hex_radius_distance(neighbor) == radius + 1 and forest_intrusion_cells.has(neighbor):
			return true
	return false

func get_forest_boundary_hexes() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not show_forest_boundary_tiles:
		return result
	for cell in _get_hexes_in_radius(map_radius + forest_boundary_rings):
		if _is_forest_boundary_hex(cell):
			result.append(cell)
	return result

func _boundary_hash(cell: Vector2i) -> int:
	return absi((cell.x * 73856093) ^ (cell.y * 19349663) ^ forest_boundary_seed)

func has_forest_boundary_tree(cell: Vector2i) -> bool:
	if not _is_forest_decorative_cell(cell) or forest_tree_density <= 0.0:
		return false
	# Axial hexes can be evenly three-coloured with q-r. Selecting one colour
	# prevents adjacent tree cells; the secondary hash trims 33% to the target.
	if posmod(cell.x - cell.y + forest_boundary_seed, 3) != 0:
		return false
	var retention := clampf(forest_tree_density * 3.0, 0.0, 1.0)
	var sample := float(_boundary_hash(cell + Vector2i(97, -53)) % 1000) / 1000.0
	return sample < retention

func _flat_hex_world_y(cell: Vector2i) -> float:
	var projected_hex := rotate_axial(cell, projection_rotation_steps)
	return hex_size * (HALF_SQRT3 * projected_hex.x + SQRT3 * projected_hex.y) * ISO_SQUISH

func _get_forest_front_y() -> float:
	var front_y := -INF
	for playable_cell in get_all_hexes():
		front_y = maxf(front_y, _flat_hex_world_y(playable_cell))
	return front_y

func _draw_forest_boundary_tiles() -> void:
	if not show_forest_boundary_tiles or forest_boundary_rings <= 0:
		return
	var visual = TerrainVisualDataLoader.find_visual(forest_boundary_ground_terrain)
	var front_y := _get_forest_front_y()

	for cell in get_forest_boundary_hexes():
		var center := hex_to_world(cell)
		var verts := get_hex_vertices(center)
		var has_tree := has_forest_boundary_tree(cell)
		var ground := Polygon2D.new()
		ground.name = "ForestBoundaryGround"
		ground.polygon = verts
		ground.color = _get_base_terrain_color(forest_boundary_ground_terrain, false).darkened(0.08)
		if visual != null:
			_apply_top_art(ground, visual.pick_top_texture(cell), center, cell)
			if ground.texture != null:
				ground.color = forest_boundary_ground_modulate if has_tree else forest_boundary_empty_modulate
		elif not has_tree:
			ground.color = forest_boundary_empty_modulate
		ground.z_index = _z_tile(cell, 0)
		ground.set_meta("forest_boundary_cell", cell)
		tile_container.add_child(ground)

		var line := Line2D.new()
		line.name = "ForestBoundaryGridLine"
		line.points = verts
		line.closed = true
		line.width = grid_line_width
		line.default_color = forest_boundary_grid_color
		line.antialiased = false
		line.z_index = _z_tile(cell, 0) + 2
		tile_container.add_child(line)

		if has_tree:
			_add_forest_boundary_tree(cell, center, front_y)

func _add_forest_boundary_tree(cell: Vector2i, center: Vector2, front_y: float) -> void:
	if forest_tree_textures.is_empty():
		return
	var seed_value := _boundary_hash(cell)
	var texture := forest_tree_textures[seed_value % forest_tree_textures.size()]
	if texture == null or texture.get_height() <= 0:
		return
	var ring_depth := maxi(0, _hex_radius_distance(cell) - map_radius)
	var height_variation := 0.86 + float((seed_value / 17) % 9) * 0.035
	height_variation *= 0.94 + minf(float(ring_depth), 3.0) * 0.02
	var target_height := forest_tree_height * height_variation
	var tree := Sprite2D.new()
	tree.name = "ForestBoundaryTree"
	tree.texture = texture
	tree.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var sprite_scale := target_height / float(texture.get_height())
	tree.scale = Vector2(sprite_scale, sprite_scale)
	tree.flip_h = seed_value % 2 == 0
	tree.modulate = forest_tree_modulate
	var anchor := center + Vector2(
		float((seed_value / 101) % 5 - 2) * hex_size * 0.045,
		hex_size * 0.18
	)
	tree.position = anchor - Vector2(0.0, target_height * 0.5)
	tree.z_index = _z_tile(cell, get_hex_height(cell)) + 10
	if center.y > front_y - hex_size * 0.35:
		tree.modulate.a = forest_front_tree_alpha
	tree.set_meta("forest_boundary_cell", cell)
	tree.set_meta("forest_variant", seed_value % forest_tree_textures.size())
	tile_container.add_child(tree)

func _render_obstacle(hex: Vector2i) -> void:
	var center = hex_to_world(hex)
	var h = get_hex_height(hex)
	var wall_h = 12.0
	var ground_verts = get_hex_vertices(center)
	var top_verts = ground_verts.duplicate()
	for i in range(6):
		top_verts[i] = Vector2(top_verts[i].x, top_verts[i].y - wall_h)

	var block = Node2D.new()
	block.z_index = _z_obstacle(hex, h)

	var top = Polygon2D.new()
	top.polygon = top_verts
	top.color = Color(0.62, 0.66, 0.70, 1.0)
	var visual = TerrainVisualDataLoader.find_visual(get_terrain_variant(hex))
	if visual != null:
		_apply_top_art(top, visual.obstacle_top, center - Vector2(0, wall_h), hex)
	block.add_child(top)

	for i in range(6):
		var p1 = top_verts[i]
		var p2 = top_verts[(i + 1) % 6]
		var gp1 = ground_verts[i]
		var gp2 = ground_verts[(i + 1) % 6]
		var face = Polygon2D.new()
		face.polygon = PackedVector2Array([p1, p2, gp2, gp1])
		var shade: float = 0.34 - 0.02 * i
		face.color = Color(shade, shade + 0.04, shade + 0.08, 1.0)
		_apply_edge_art(face, hex, true)
		block.add_child(face)
	block.move_child(top, block.get_child_count() - 1)

	var outline = Line2D.new()
	outline.points = top_verts
	outline.closed = true
	outline.width = 1.2
	outline.default_color = Color(0.1, 0.1, 0.12, 0.9)
	block.add_child(outline)

	tile_container.add_child(block)

func _cliff_color(base: Color, edge: int) -> Color:
	var shade := 0.32 + 0.09 * sin(deg_to_rad(60.0 * edge + 30.0))
	var color := base.lerp(Color(0.20, 0.23, 0.25), 0.35).darkened(shade)
	color.a = 1.0
	return color

func _add_cliff_details(p1: Vector2, p2: Vector2, depth: float, z: int, base: Color, seed_value: int) -> void:
	var rim := Line2D.new()
	rim.name = "CliffRim"
	rim.points = PackedVector2Array([p1, p2])
	rim.width = maxf(0.8, hex_size * 0.045)
	rim.default_color = base.lightened(0.18)
	rim.default_color.a = 0.72
	rim.z_index = z
	tile_container.add_child(rim)
	if depth < elevation_step * 0.72:
		return
	var ratio := 0.48 + float(seed_value % 5 - 2) * 0.035
	var inset := (p2 - p1).normalized() * hex_size * 0.08
	var drop := Vector2(0, depth * ratio)
	var strata := Line2D.new()
	strata.name = "CliffStrata"
	strata.points = PackedVector2Array([p1 + inset + drop, (p1 + p2) * 0.5 + drop + Vector2(0, float(seed_value % 3 - 1)), p2 - inset + drop])
	strata.width = maxf(0.65, hex_size * 0.032)
	strata.default_color = Color(0.10, 0.12, 0.13, 0.38)
	strata.z_index = z
	tile_container.add_child(strata)

func _decoration_hash(cell: Vector2i) -> int:
	return absi((cell.x * 73856093) ^ (cell.y * 19349663) ^ 83492791)

func _add_ground_decoration(poly: Polygon2D, cell: Vector2i, visual: TerrainVisualData, center: Vector2) -> void:
	if visual == null or visual.decoration_texture == null or is_obstacle(cell):
		return
	if get_cell_surface_data(cell) != null:
		return
	var seed_value := _decoration_hash(cell)
	if float(seed_value % 1000) / 1000.0 >= visual.decoration_density:
		return
	# Keep adjacent decorated cells apart without using frame-dependent randomness.
	for neighbor in get_neighbors(cell):
		if _decoration_hash(neighbor) % 1000 < seed_value % 1000:
			return
	var sprite := Sprite2D.new()
	sprite.name = "GroundDecoration"
	sprite.texture = visual.decoration_texture
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var width := hex_size * (0.65 + float((seed_value / 1000) % 5) * 0.06)
	sprite.scale = Vector2.ONE * width / sprite.texture.get_width()
	sprite.flip_h = seed_value % 2 == 0
	sprite.position = center + Vector2(float((seed_value / 7) % 5 - 2) * hex_size * 0.08, hex_size * 0.12)
	# Decorations stay beneath range indicators and inherit the tile's surface tint.
	poly.add_child(sprite)

## Continuous mode samples logical ground-plane coordinates. This keeps the art
## attached while the projection rotates and applies the same Y squash as the board.
func _apply_top_art(poly: Polygon2D, texture: Texture2D, center: Vector2, cell: Vector2i = Vector2i.ZERO) -> void:
	if texture == null:
		return
	poly.texture = texture
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	poly.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	poly.color = Color.WHITE
	var uv := PackedVector2Array()
	for point in poly.polygon:
		if use_continuous_terrain_art:
			var source_center := Vector2(
				hex_size * 1.5 * cell.x,
				hex_size * (HALF_SQRT3 * cell.x + SQRT3 * cell.y)
			)
			var local_screen: Vector2 = point - center
			var local_plane := Vector2(local_screen.x, local_screen.y / ISO_SQUISH)
			local_plane = local_plane.rotated(-float(projection_rotation_steps) * PI / 3.0)
			var source_point := source_center + local_plane + Vector2.ONE * terrain_art_world_size * 2.0
			uv.append(source_point / terrain_art_world_size * texture.get_size())
		else:
			var local: Vector2 = point - center
			uv.append(Vector2(local.x / (hex_size * 2.0) + 0.5,
				local.y / (hex_size * SQRT3 * ISO_SQUISH) + 0.5) * texture.get_size())
	poly.uv = uv

func _add_surface_visual(cell: Vector2i, center: Vector2, verts: PackedVector2Array, height: int, visual: SurfaceVisualData) -> void:
	if visual.overlay_texture != null:
		var overlay := Polygon2D.new()
		overlay.name = "SurfaceOverlay_%s" % visual.surface_id
		overlay.polygon = verts
		overlay.texture = visual.overlay_texture
		overlay.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		overlay.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		overlay.color = visual.overlay_modulate
		overlay.uv = _surface_overlay_uv(verts, center, cell, visual.overlay_texture, visual.world_size)
		overlay.z_index = _z_tile(cell, height) + 1
		overlay.set_meta("surface_visual_id", visual.surface_id)
		overlay.set_meta("surface_visual_role", "overlay")
		tile_container.add_child(overlay)

	if visual.edge_width > 0.0 and visual.edge_color.a > 0.0:
		for direction_index in range(DIRS.size()):
			var neighbor := cell + DIRS[direction_index]
			if is_valid_hex(neighbor) and get_cell_surface_id(neighbor) == visual.surface_id:
				continue
			var edge_index := posmod(direction_index + projection_rotation_steps, 6)
			var edge := Line2D.new()
			edge.name = "SurfaceOuterEdge_%s" % visual.surface_id
			edge.points = PackedVector2Array([verts[edge_index], verts[(edge_index + 1) % 6]])
			edge.width = visual.edge_width
			edge.default_color = visual.edge_color
			edge.antialiased = true
			edge.z_index = _z_tile(cell, height) + 2
			edge.set_meta("surface_visual_id", visual.surface_id)
			edge.set_meta("surface_visual_role", "outer_edge")
			tile_container.add_child(edge)

	if visual.effect_texture != null and visual.effect_density > 0.0:
		var seed_value := _decoration_hash(cell + Vector2i(431, -277))
		if float(seed_value % 1000) / 1000.0 < visual.effect_density:
			_add_surface_loop_effect(cell, center, height, visual, seed_value)

func _blend_surface_base_tint(base_color: Color, surface: Resource, visual: SurfaceVisualData) -> Color:
	var strength := visual.base_tint_strength if visual != null else 1.0
	var amount := clampf(surface.tint.a * strength, 0.0, 1.0)
	var target := Color(surface.tint.r, surface.tint.g, surface.tint.b, 1.0)
	return base_color.lerp(target, amount)

func _surface_overlay_uv(verts: PackedVector2Array, center: Vector2, cell: Vector2i, texture: Texture2D, world_size: float) -> PackedVector2Array:
	var uv := PackedVector2Array()
	var safe_world_size := maxf(1.0, world_size)
	var source_center := Vector2(
		hex_size * 1.5 * cell.x,
		hex_size * (HALF_SQRT3 * cell.x + SQRT3 * cell.y)
	)
	for point in verts:
		var local_screen: Vector2 = point - center
		var local_plane := Vector2(local_screen.x, local_screen.y / ISO_SQUISH)
		local_plane = local_plane.rotated(-float(projection_rotation_steps) * PI / 3.0)
		var source_point := source_center + local_plane + Vector2.ONE * safe_world_size * 2.0
		uv.append(source_point / safe_world_size * texture.get_size())
	return uv

func _add_surface_loop_effect(cell: Vector2i, center: Vector2, height: int, visual: SurfaceVisualData, seed_value: int) -> void:
	var effect := SurfaceLoopSprite.new()
	effect.name = "SurfaceLoop_%s" % visual.surface_id
	effect.texture = visual.effect_texture
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	effect.hframes = maxi(1, visual.effect_frames)
	effect.animation_fps = visual.effect_fps * (0.92 + float(seed_value % 7) * 0.025)
	effect.phase_seconds = float((seed_value / 11) % 100) / maxf(1.0, visual.effect_fps)
	var frame_height := float(visual.effect_texture.get_height())
	var target_height := hex_size * visual.effect_height_in_hexes * (0.88 + float((seed_value / 101) % 7) * 0.035)
	var effect_scale := target_height / maxf(1.0, frame_height)
	effect.scale = Vector2(effect_scale, effect_scale)
	effect.flip_h = seed_value % 2 == 0
	effect.modulate = visual.effect_modulate
	effect.position = center + Vector2(
		float((seed_value / 17) % 5 - 2) * hex_size * 0.055,
		-target_height * 0.42 + hex_size * 0.18
	)
	effect.z_index = _z_tile(cell, height) + 6
	effect.set_meta("surface_visual_id", visual.surface_id)
	effect.set_meta("surface_visual_role", "loop_effect")
	tile_container.add_child(effect)

func _draw_terrain_transitions() -> void:
	if terrain_transition_strength <= 0.0:
		return
	for cell in get_all_hexes():
		if is_forest_intrusion_cell(cell):
			continue
		var height := get_hex_height(cell)
		var center := hex_to_world(cell)
		var verts := get_hex_vertices(center)
		for direction in range(3):
			var neighbor := cell + DIRS[direction]
			if not is_valid_hex(neighbor) or is_forest_intrusion_cell(neighbor) or get_hex_height(neighbor) != height:
				continue
			var from_id := get_terrain_variant(cell)
			var to_id := get_terrain_variant(neighbor)
			if from_id == to_id:
				continue
			var edge_idx := posmod(direction + projection_rotation_steps, 6)
			var p1 := verts[edge_idx]
			var p2 := verts[(edge_idx + 1) % 6]
			var tangent := (p2 - p1).normalized()
			var jitter := float((_decoration_hash(cell + neighbor) % 5) - 2) * hex_size * 0.025
			var midpoint := (p1 + p2) * 0.5 + tangent.rotated(PI * 0.5) * jitter
			var transition := Line2D.new()
			transition.name = "TerrainTransition"
			transition.points = PackedVector2Array([p1, midpoint, p2])
			transition.width = maxf(1.2, hex_size * 0.12)
			transition.joint_mode = Line2D.LINE_JOINT_ROUND
			transition.begin_cap_mode = Line2D.LINE_CAP_NONE
			transition.end_cap_mode = Line2D.LINE_CAP_NONE
			var blended := _get_base_terrain_color(from_id, false).lerp(_get_base_terrain_color(to_id, false), 0.5)
			blended.a = terrain_transition_strength
			transition.default_color = blended
			transition.z_index = _z_tile(cell, height) + 1
			tile_container.add_child(transition)

func _apply_edge_art(poly: Polygon2D, hex: Vector2i, obstacle: bool = false) -> void:
	var visual = TerrainVisualDataLoader.find_visual(get_terrain_variant(hex))
	if visual == null:
		return
	var texture: Texture2D = visual.obstacle_side if obstacle else visual.edge_texture
	if texture == null:
		return
	poly.texture = texture
	poly.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var size := texture.get_size()
	poly.uv = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
	poly.color = Color(0.55, 0.59, 0.63)

func clear_map() -> void:
	terrain_height.clear()
	terrain_variant_map.clear()
	obstacle_cells.clear()
	blocked_cells.clear()
	forest_intrusion_cells.clear()
	unit_on_cell.clear()
	cell_surfaces.clear()
	surface_duration_rounds.clear()
	surface_expiry_restore_by_cell.clear()
	electrified_water_overload_rounds.clear()
	temporary_block_cells.clear()
	spawned_walls.clear()
	object_map.clear()

func reset_level_layout() -> void:
	clear_highlights()
	cell_surfaces.clear()
	surface_duration_rounds.clear()
	surface_expiry_restore_by_cell.clear()
	electrified_water_overload_rounds.clear()
	temporary_block_cells.clear()
	obstacle_cells.clear()
	terrain_height.clear()
	terrain_variant_map.clear()
	blocked_cells.clear()
	forest_intrusion_cells.clear()
	unit_on_cell.clear()
	object_map.clear()
	spawned_walls.clear()
	if obstacle_layer != null:
		for child in obstacle_layer.get_children():
			child.queue_free()

func find_path(from_hex: Vector2i, to_hex: Vector2i, ignore_unit = null, allow_pass_through_allies: bool = false) -> Array[Vector2i]:
	if from_hex == to_hex:
		return []
	if not is_valid_hex(to_hex):
		return []
	if obstacle_cells.has(to_hex) or temporary_block_cells.has(to_hex) or forest_intrusion_cells.has(to_hex):
		return []
	var terrain = get_terrain_variant(to_hex)
	if terrain == TERRAIN_DEEP_WATER or terrain == TERRAIN_CHASM:
		return []
	var dest_occupant = unit_on_cell.get(to_hex, null)
	if dest_occupant != null and dest_occupant != ignore_unit:
		return []

	var best_cost: Dictionary = {from_hex: 0}
	var came_from: Dictionary = {}
	var open: Array[Vector2i] = [from_hex]

	while not open.is_empty():
		var best_idx := 0
		var current: Vector2i = open[0]
		var current_cost: int = int(best_cost[current])
		for i in range(1, open.size()):
			if int(best_cost[open[i]]) < current_cost:
				best_idx = i
				current = open[i]
				current_cost = int(best_cost[current])
		open.remove_at(best_idx)

		if current == to_hex:
			break

		for n in get_neighbors(current):
			if not can_traverse(current, n, ignore_unit, allow_pass_through_allies):
				continue
			var step_cost = get_step_buffer_cost(current, n)
			var new_cost = current_cost + step_cost
			if best_cost.has(n) and int(best_cost[n]) <= new_cost:
				continue
			best_cost[n] = new_cost
			came_from[n] = current
			if not open.has(n):
				open.append(n)

	if not came_from.has(to_hex):
		return []

	var path: Array[Vector2i] = []
	var step = to_hex
	while step != from_hex:
		path.push_front(step)
		step = came_from[step]
	return path

func get_reachable_hexes(origin: Vector2i, max_cost: int) -> Array[Vector2i]:
	return get_reachable_cells(origin, max_cost)

func get_reachable_cells(origin: Vector2i, max_cost: int, ignore_unit = null, allow_pass_through_allies: bool = false) -> Array[Vector2i]:
	var reachable: Array[Vector2i] = []
	var best_cost: Dictionary = {origin: 0}
	var queue: Array = [[origin, 0]]

	while queue.size() > 0:
		var entry = queue.pop_front()
		var hex: Vector2i = entry[0]
		var cost: int = entry[1]

		if cost > 0:
			var occupant = unit_on_cell.get(hex, null)
			if (occupant == null or occupant == ignore_unit) and not reachable.has(hex):
				reachable.append(hex)

		for n in get_neighbors(hex):
			if not can_traverse(hex, n, ignore_unit, allow_pass_through_allies):
				continue
			var step_cost = get_step_buffer_cost(hex, n)
			var new_cost = cost + step_cost
			if new_cost > max_cost:
				continue
			if best_cost.has(n) and best_cost[n] <= new_cost:
				continue
			best_cost[n] = new_cost
			queue.append([n, new_cost])

	return reachable

func _z_tile(hex: Vector2i, h: int) -> int:
	var projected_hex := rotate_axial(hex, projection_rotation_steps)
	var base_y = hex_size * (HALF_SQRT3 * projected_hex.x + SQRT3 * projected_hex.y) * ISO_SQUISH
	return roundi(base_y) + h * elevation_step

func _z_face(hex: Vector2i, h: int) -> int:
	return _z_tile(hex, h) - 1

func _z_obstacle(hex: Vector2i, h: int) -> int:
	return _z_tile(hex, h) + 10

func highlight_hexes(hexes: Array, color: Color) -> void:
	clear_highlights()
	for hex in hexes:
		var center = hex_to_world(hex)
		var verts = get_hex_vertices(center)
		var poly = Polygon2D.new()
		poly.polygon = verts
		poly.color = color
		poly.z_index = _z_tile(hex, get_hex_height(hex)) + 5
		poly.set_meta("projection_cell", hex)
		highlight_layer.add_child(poly)
		_highlight_polys.append(poly)

func clear_highlights() -> void:
	for p in _highlight_polys:
		if is_instance_valid(p):
			p.queue_free()
	_highlight_polys.clear()
	clear_path_preview()

func _clear_cursor_highlight() -> void:
	for p in _cursor_polys:
		if is_instance_valid(p):
			p.queue_free()
	_cursor_polys.clear()

func draw_path_preview(cells: Array) -> void:
	clear_path_preview()
	if cells.is_empty():
		return
	var points := PackedVector2Array()
	var max_z := 0
	for cell in cells:
		var center := hex_to_world(cell)
		points.append(center)
		var z := _z_tile(cell, get_hex_height(cell))
		if z > max_z:
			max_z = z
	var line := Line2D.new()
	line.name = "MovePathPreview"
	line.points = points
	line.width = 2.0
	line.default_color = Color.WHITE
	line.z_as_relative = false
	line.z_index = max_z + 10
	line.sharp_limit = 0.0
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.set_meta("projection_cells", cells.duplicate())
	highlight_layer.add_child(line)
	_move_path_line = line

func clear_path_preview() -> void:
	if _move_path_line != null and is_instance_valid(_move_path_line):
		_move_path_line.queue_free()
	_move_path_line = null

# ═══════════════════════════════════════════════════════════════
#  Compatibility aliases (IsoGrid duck-typing)
# ═══════════════════════════════════════════════════════════════

func is_valid_cell(cell: Vector2i) -> bool:
	return is_valid_hex(cell)

func get_cell_height(cell: Vector2i) -> int:
	return get_hex_height(cell)

func set_cell_height(cell: Vector2i, height: int) -> void:
	set_hex_height(cell, height)

func get_cell_terrain_variant(cell: Vector2i) -> String:
	return get_terrain_variant(cell)

func set_cell_terrain_variant(cell: Vector2i, variant: String) -> void:
	set_terrain_variant(cell, variant)

func is_obstacle_cell(cell: Vector2i) -> bool:
	return is_obstacle(cell)

func get_all_cells() -> Array:
	return get_all_hexes()

func get_cell_center(cell: Vector2i) -> Vector2:
	return hex_to_world(cell)

func get_tile_polygon(cell: Vector2i) -> PackedVector2Array:
	return get_hex_polygon(cell)

func get_display_polygon(cell: Vector2i) -> PackedVector2Array:
	return get_hex_polygon(cell)

func cell_to_world(cell: Vector2i) -> Vector2:
	return hex_to_world(cell)

func world_to_cell(world: Vector2) -> Vector2i:
	return world_to_hex(world)

func is_displacement_blocked(cell: Vector2i) -> bool:
	return forest_intrusion_cells.has(cell)

func is_ramp_cell(cell: Vector2i) -> bool:
	return false

func get_ramp_uphill_dir(cell: Vector2i) -> Vector2i:
	return Vector2i.ZERO

var map_width: int:
	get: return map_radius * 2 + 1
var map_height: int:
	get: return map_radius * 2 + 1

var tile_width: float:
	get: return hex_size * 2.0
var tile_height: float:
	get: return hex_size * sqrt(3.0)

func set_ramp_cell(cell: Vector2i, dir: Vector2i) -> void:
	pass

func clear_ramp_cell(cell: Vector2i) -> void:
	pass

func get_obstacle_cells() -> Array:
	return obstacle_cells.keys()

# ═══════════════════════════════════════════════════════════════
#  Hex distance
# ═══════════════════════════════════════════════════════════════

static func hex_distance(a: Vector2i, b: Vector2i) -> int:
	var dq = a.x - b.x
	var dr = a.y - b.y
	return (abs(dq) + abs(dr) + abs(dq + dr)) / 2

# ═══════════════════════════════════════════════════════════════
#  Targeting / AoE (hex-distance based)
# ═══════════════════════════════════════════════════════════════

func get_cells_in_range(origin: Vector2i, max_range: int, min_range: int = 1) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for hex in get_all_hexes():
		var dist = hex_distance(origin, hex)
		if dist >= min_range and dist <= max_range:
			result.append(hex)
	return result

func get_cells_in_range_8(origin: Vector2i, max_range: int, min_range: int = 1) -> Array[Vector2i]:
	return get_cells_in_range(origin, max_range, min_range)

func get_aoe_cells(origin: Vector2i, radius: int) -> Array[Vector2i]:
	return get_cells_in_range(origin, radius, 0)

# ═══════════════════════════════════════════════════════════════
#  Hex line drawing (cube coordinate interpolation)
# ═══════════════════════════════════════════════════════════════

func _hex_round_cube(q: float, r: float, s: float) -> Vector2i:
	var rq = roundi(q)
	var rr = roundi(r)
	var rs = roundi(s)
	var q_diff = abs(rq - q)
	var r_diff = abs(rr - r)
	var s_diff = abs(rs - s)
	if q_diff > r_diff and q_diff > s_diff:
		rq = -rr - rs
	elif r_diff > s_diff:
		rr = -rq - rs
	return Vector2i(rq, rr)

func get_line_cells(from_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_valid_hex(from_cell) or not is_valid_hex(to_cell):
		return result
	var dist = hex_distance(from_cell, to_cell)
	if dist == 0:
		result.append(from_cell)
		return result

	var fq = float(from_cell.x)
	var fr = float(from_cell.y)
	var tq = float(to_cell.x)
	var tr = float(to_cell.y)
	var fs = -fq - fr
	var ts = -tq - tr

	for i in range(dist + 1):
		var t = float(i) / float(dist)
		var lq = fq + (tq - fq) * t
		var lr = fr + (tr - fr) * t
		var ls = fs + (ts - fs) * t
		var cell = _hex_round_cube(lq, lr, ls)
		if result.is_empty() or result[result.size() - 1] != cell:
			result.append(cell)

	return result

# ═══════════════════════════════════════════════════════════════
#  Line of sight
# ═══════════════════════════════════════════════════════════════

func has_linear_trajectory_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not is_valid_hex(from_cell) or not is_valid_hex(to_cell):
		return false
	if from_cell == to_cell:
		return true

	var line = get_line_cells(from_cell, to_cell)
	if line.size() <= 2:
		return true
	var shot_height = get_hex_height(from_cell)
	for i in range(1, line.size() - 1):
		var cell = line[i]
		if is_obstacle(cell):
			return false
		if get_hex_height(cell) > shot_height:
			return false
		var surface_id = cell_surfaces.get(cell, "")
		if surface_id != "" and surface_id != "none":
			pass
	return true

func has_ranged_target_line_of_sight(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	return has_linear_trajectory_line_of_sight(from_cell, to_cell)

# ═══════════════════════════════════════════════════════════════
#  Movement / pathfinding
# ═══════════════════════════════════════════════════════════════

func can_traverse(from_cell: Vector2i, to_cell: Vector2i, ignore_unit = null, allow_pass_through_allies: bool = false) -> bool:
	if from_cell == to_cell:
		return false
	if not is_valid_hex(to_cell):
		return false
	if obstacle_cells.has(to_cell):
		return false
	if forest_intrusion_cells.has(to_cell):
		return false
	if temporary_block_cells.has(to_cell):
		return false

	var terrain = get_terrain_variant(to_cell)
	if terrain == TERRAIN_DEEP_WATER or terrain == TERRAIN_CHASM:
		return false

	var neighbors = get_neighbors(from_cell)
	if not to_cell in neighbors:
		return false

	var from_h = get_hex_height(from_cell)
	var to_h = get_hex_height(to_cell)
	if abs(from_h - to_h) > 1:
		return false

	var occupant = unit_on_cell.get(to_cell, null)
	if occupant != null and occupant != ignore_unit:
		if allow_pass_through_allies:
			if is_instance_valid(occupant) and is_instance_valid(ignore_unit):
				var ignore_team = ignore_unit.data.team if ignore_unit.data != null else null
				var occ_team = occupant.data.team if occupant.data != null else null
				if occ_team != null and ignore_team != null and occ_team == ignore_team:
					return true
		return false

	return true

func get_step_buffer_cost(from_cell: Vector2i, to_cell: Vector2i) -> int:
	var from_h = get_hex_height(from_cell)
	var to_h = get_hex_height(to_cell)
	var base_cost = 1
	if to_h > from_h:
		base_cost = 2
	var move_multiplier = 1.0
	var surface_id = cell_surfaces.get(to_cell, "")
	if surface_id != "" and surface_id != "none":
		pass
	return maxi(1, ceili(float(base_cost) * move_multiplier))

func get_step_ap_cost(from_cell: Vector2i, to_cell: Vector2i) -> int:
	return get_step_buffer_cost(from_cell, to_cell)

func get_reachable_tiered(origin: Vector2i, buffer: int, move_rate: int,
		max_ap: int, ignore_unit = null, allow_pass_through_allies: bool = false) -> Dictionary:
	var max_buf_cost: int = buffer + max_ap * move_rate
	var best_buf: Dictionary = {origin: 0}
	var queue: Array = [[origin, 0]]
	var result: Dictionary = {}

	while queue.size() > 0:
		var item = queue.pop_front()
		var cell: Vector2i = item[0]
		var buf_cost: int = item[1]

		if buf_cost > 0:
			var ap_tier: int = 0
			if buf_cost > buffer:
				var shortfall = buf_cost - buffer
				ap_tier = mini((shortfall + move_rate - 1) / move_rate, 2)
			var occupant = unit_on_cell.get(cell, null)
			if (occupant == null or occupant == ignore_unit) and (not result.has(cell) or int(result[cell]) > ap_tier):
				result[cell] = ap_tier

		for n in get_neighbors(cell):
			if not can_traverse(cell, n, ignore_unit, allow_pass_through_allies):
				continue
			var step_cost = get_step_buffer_cost(cell, n)
			var new_buf_cost = buf_cost + step_cost
			if new_buf_cost > max_buf_cost:
				continue
			if best_buf.has(n) and int(best_buf[n]) <= new_buf_cost:
				continue
			best_buf[n] = new_buf_cost
			queue.append([n, new_buf_cost])

	return result

# ═══════════════════════════════════════════════════════════════
#  Highlight event handlers
# ═══════════════════════════════════════════════════════════════

func _on_highlight_requested(cells: Array, mode: String) -> void:
	var color := Color.WHITE
	match mode:
		"move":   color = COLOR_MOVE
		"attack": color = COLOR_ATTACK
		"skill":  color = COLOR_SKILL
		"select": color = COLOR_SELECT
		"path":   color = COLOR_PATH
		"move_unreachable": color = COLOR_MOVE_UNREACHABLE
		"jump_down": color = Color(0.66, 0.38, 0.95, 0.72)
		"attackable_enemy": color = COLOR_ATTACKABLE_ENEMY
	append_highlight_hexes(cells, color)

func append_highlight_hexes(hexes: Array, color: Color) -> void:
	for hex in hexes:
		var center = hex_to_world(hex)
		var verts = get_hex_vertices(center)
		var poly = Polygon2D.new()
		poly.polygon = verts
		poly.color = color
		poly.z_index = _z_tile(hex, get_hex_height(hex)) + 5
		poly.set_meta("projection_cell", hex)
		highlight_layer.add_child(poly)
		_highlight_polys.append(poly)

func _on_cell_hovered(cell: Vector2i) -> void:
	_hovered_cell = cell
	_clear_cursor_highlight()
	if not is_valid_hex(cell) or is_forest_intrusion_cell(cell):
		return
	var poly = get_hex_polygon(cell)
	var line = Line2D.new()
	line.points = poly
	line.closed = true
	line.width = 2.0
	line.default_color = Color.WHITE
	line.z_as_relative = false
	line.z_index = _z_tile(cell, get_hex_height(cell)) + 1
	line.set_meta("projection_cell", cell)
	highlight_layer.add_child(line)
	_cursor_polys.append(line)

# ═══════════════════════════════════════════════════════════════
#  Unit tracking
# ═══════════════════════════════════════════════════════════════

func set_unit_on_cell(cell: Vector2i, unit) -> void:
	if unit:
		unit_on_cell[cell] = unit
		blocked_cells[cell] = true
	else:
		unit_on_cell.erase(cell)
		if obstacle_cells.has(cell) or forest_intrusion_cells.has(cell):
			blocked_cells[cell] = true
		else:
			blocked_cells.erase(cell)

func get_unit_on_cell(cell: Vector2i):
	return unit_on_cell.get(cell, null)

# ═══════════════════════════════════════════════════════════════
#  Surface storage (basic)
# ═══════════════════════════════════════════════════════════════

func set_cell_surface(cell: Vector2i, surface_id: String, propagate_from_water: bool = true, override_duration_rounds: int = -1, expire_restore_surface_id: String = "") -> void:
	if not is_valid_hex(cell):
		return
	if get_terrain_variant(cell) == TERRAIN_CHASM and surface_id != "" and surface_id != "none":
		return
	if surface_id == "" or surface_id == "none":
		cell_surfaces.erase(cell)
		surface_duration_rounds.erase(cell)
		surface_expiry_restore_by_cell.erase(cell)
		electrified_water_overload_rounds.erase(cell)
		return
	cell_surfaces[cell] = surface_id
	if override_duration_rounds > 0:
		surface_duration_rounds[cell] = override_duration_rounds
	elif surface_id == "fire" or surface_id == "steam":
		surface_duration_rounds[cell] = 3
	elif surface_id == "electrified_water" or surface_id == "ice":
		surface_duration_rounds[cell] = 2
	else:
		surface_duration_rounds.erase(cell)
	if expire_restore_surface_id.is_empty():
		surface_expiry_restore_by_cell.erase(cell)
	else:
		surface_expiry_restore_by_cell[cell] = expire_restore_surface_id
	if surface_id != "electrified_water":
		electrified_water_overload_rounds.erase(cell)

func clear_cell_surface(cell: Vector2i) -> void:
	if is_valid_hex(cell):
		cell_surfaces.erase(cell)
		surface_duration_rounds.erase(cell)
		surface_expiry_restore_by_cell.erase(cell)
		electrified_water_overload_rounds.erase(cell)

func consume_ice_surface(cell: Vector2i) -> void:
	if get_cell_surface_id(cell) != "ice":
		return
	var restore_surface_id := String(surface_expiry_restore_by_cell.get(cell, ""))
	if restore_surface_id.is_empty():
		clear_cell_surface(cell)
	else:
		set_cell_surface(cell, restore_surface_id, false)

func clear_all_surfaces() -> void:
	cell_surfaces.clear()
	surface_duration_rounds.clear()
	surface_expiry_restore_by_cell.clear()
	electrified_water_overload_rounds.clear()
	temporary_block_cells.clear()

func get_cell_surface_id(cell: Vector2i) -> String:
	if not is_valid_hex(cell):
		return "none"
	return String(cell_surfaces.get(cell, "none"))

func set_electrified_water_overload(cell: Vector2i, rounds: int = 1) -> void:
	if not is_valid_hex(cell) or get_cell_surface_id(cell) != "electrified_water":
		return
	electrified_water_overload_rounds[cell] = maxi(1, rounds)

func is_electrified_water_overloaded(cell: Vector2i) -> bool:
	return get_cell_surface_id(cell) == "electrified_water" and int(electrified_water_overload_rounds.get(cell, 0)) > 0

func get_surface_move_multiplier(cell: Vector2i) -> float:
	var surface_id = get_cell_surface_id(cell)
	if surface_id == "" or surface_id == "none":
		return 1.0
	return 1.0

func get_cell_hover_text(cell: Vector2i) -> String:
	var lines: Array[String] = []
	lines.append("Hex: (%d, %d)" % [cell.x, cell.y])
	lines.append("地形: %s" % get_terrain_variant(cell))
	lines.append("高度: %d" % get_hex_height(cell))
	var surf_id: String = get_cell_surface_id(cell)
	if surf_id != "none" and not surf_id.is_empty():
		var surf = get_cell_surface_data(cell)
		if surf != null:
			lines.append("地表: %s" % surf.surface_id)
		else:
			lines.append("地表: %s" % surf_id)
	if is_obstacle(cell):
		lines.append("[障礙物]")
	return "\n".join(lines)

func get_surface_data(surface_id: String):
	if surface_id == "none" or surface_id.is_empty():
		return null
	return surface_catalog.get(surface_id, null)

func get_cell_surface_data(cell: Vector2i):
	return get_surface_data(get_cell_surface_id(cell))

# ═══════════════════════════════════════════════════════════════
#  Temporary blocks
# ═══════════════════════════════════════════════════════════════

func set_temporary_block(cell: Vector2i, rounds: int = 1) -> void:
	if not is_valid_hex(cell):
		return
	if rounds <= 0 or obstacle_cells.has(cell):
		return
	temporary_block_cells[cell] = maxi(int(temporary_block_cells.get(cell, 0)), rounds)

func clear_temporary_block(cell: Vector2i) -> void:
	temporary_block_cells.erase(cell)

func is_temporary_blocked(cell: Vector2i) -> bool:
	if not is_valid_hex(cell):
		return false
	return temporary_block_cells.has(cell)

func advance_temporary_blocks_round() -> void:
	for cell in temporary_block_cells.keys().duplicate():
		var next_rounds := int(temporary_block_cells[cell]) - 1
		if next_rounds <= 0:
			temporary_block_cells.erase(cell)
		else:
			temporary_block_cells[cell] = next_rounds

# ═══════════════════════════════════════════════════════════════
#  Spawned walls
# ═══════════════════════════════════════════════════════════════

func set_spawned_wall(cell: Vector2i, hp: int = 2, rounds: int = 3) -> void:
	if not is_valid_hex(cell):
		return
	if hp <= 0 or rounds <= 0:
		return
	set_obstacle(cell)
	spawned_walls[cell] = {
		"hp": hp,
		"rounds": rounds,
	}

func has_spawned_wall(cell: Vector2i) -> bool:
	if not is_valid_hex(cell):
		return false
	return spawned_walls.has(cell)

func damage_spawned_wall(cell: Vector2i, damage: int) -> Dictionary:
	var result := {
		"hit": false,
		"destroyed": false,
		"hp": 0,
		"rounds": 0,
	}
	if not has_spawned_wall(cell):
		return result
	var wall: Dictionary = (spawned_walls[cell] as Dictionary).duplicate(true)
	var applied := maxi(1, damage)
	wall["hp"] = maxi(0, int(wall.get("hp", 0)) - applied)
	result["hit"] = true
	result["hp"] = int(wall.get("hp", 0))
	result["rounds"] = int(wall.get("rounds", 0))
	if int(wall.get("hp", 0)) <= 0:
		spawned_walls.erase(cell)
		remove_obstacle(cell)
		result["destroyed"] = true
		draw_base_map()
	else:
		spawned_walls[cell] = wall
	return result

func advance_spawned_walls_round() -> void:
	var changed := false
	for cell in spawned_walls.keys().duplicate():
		var wall: Dictionary = (spawned_walls[cell] as Dictionary).duplicate(true)
		var next_rounds := int(wall.get("rounds", 0)) - 1
		if next_rounds <= 0:
			spawned_walls.erase(cell)
			remove_obstacle(cell)
			changed = true
		else:
			wall["rounds"] = next_rounds
			spawned_walls[cell] = wall
	if changed:
		draw_base_map()

# ═══════════════════════════════════════════════════════════════
#  Surface utility (BFS flood fill)
# ═══════════════════════════════════════════════════════════════

func find_connected_surfaces(origin: Vector2i, search_surface_id: String) -> Array[Vector2i]:
	if not is_valid_hex(origin):
		return []
	if get_cell_surface_id(origin) != search_surface_id:
		return []

	var visited: Dictionary = {origin: true}
	var queue: Array[Vector2i] = [origin]
	var result: Array[Vector2i] = [origin]

	while queue.size() > 0:
		var cell = queue.pop_front()
		for n in get_neighbors(cell):
			if visited.has(n):
				continue
			if not is_valid_hex(n):
				continue
			if get_cell_surface_id(n) != search_surface_id:
				continue
			visited[n] = true
			queue.append(n)
			result.append(n)

	return result

func convert_surfaces(cells: Array, from_surface_id: String, to_surface_id: String) -> void:
	for cell in cells:
		if is_valid_hex(cell) and get_cell_surface_id(cell) == from_surface_id:
			set_cell_surface(cell, to_surface_id)

# ═══════════════════════════════════════════════════════════════
#  Object map
# ═══════════════════════════════════════════════════════════════

func set_cell_object(cell: Vector2i, object_type: int) -> void:
	if is_valid_hex(cell):
		object_map[cell] = object_type

func clear_cell_object(cell: Vector2i) -> void:
	object_map.erase(cell)

func get_cell_object_type(cell: Vector2i) -> int:
	return int(object_map.get(cell, -1))

func has_cell_object(cell: Vector2i) -> bool:
	return object_map.has(cell)

# ═══════════════════════════════════════════════════════════════
#  Round advancement
# ═══════════════════════════════════════════════════════════════

func advance_surface_round() -> void:
	var fire_to_clear: Array = []
	var steam_to_clear: Array = []
	var water_to_clear: Array = []
	var electrified_to_water: Array = []
	var ice_to_expire: Array = []
	for cell in electrified_water_overload_rounds.keys().duplicate():
		var rounds_left := int(electrified_water_overload_rounds[cell]) - 1
		if rounds_left <= 0:
			electrified_water_overload_rounds.erase(cell)
		else:
			electrified_water_overload_rounds[cell] = rounds_left
	for cell in cell_surfaces.keys():
		var sid := get_cell_surface_id(cell)
		if sid == "fire":
			var rounds_left = int(surface_duration_rounds.get(cell, 3)) - 1
			if rounds_left <= 0:
				fire_to_clear.append(cell)
			else:
				surface_duration_rounds[cell] = rounds_left
		elif sid == "steam":
			var rounds_left = int(surface_duration_rounds.get(cell, 3)) - 1
			if rounds_left <= 0:
				steam_to_clear.append(cell)
			else:
				surface_duration_rounds[cell] = rounds_left
		elif sid == "water" and surface_duration_rounds.has(cell):
			var water_rounds_left = int(surface_duration_rounds[cell]) - 1
			if water_rounds_left <= 0:
				water_to_clear.append(cell)
			else:
				surface_duration_rounds[cell] = water_rounds_left
		elif sid == "electrified_water":
			var rounds_left = int(surface_duration_rounds.get(cell, 2)) - 1
			if rounds_left <= 0:
				electrified_to_water.append(cell)
			else:
				surface_duration_rounds[cell] = rounds_left
		elif sid == "ice":
			var ice_rounds_left = int(surface_duration_rounds.get(cell, 2)) - 1
			if ice_rounds_left <= 0:
				ice_to_expire.append(cell)
			else:
				surface_duration_rounds[cell] = ice_rounds_left

	for cell in fire_to_clear:
		clear_cell_surface(cell)
	for cell in steam_to_clear:
		clear_cell_surface(cell)
	for cell in water_to_clear:
		clear_cell_surface(cell)
	for cell in electrified_to_water:
		set_cell_surface(cell, "water", false)
	for cell in ice_to_expire:
		var restore_surface_id := String(surface_expiry_restore_by_cell.get(cell, ""))
		if restore_surface_id.is_empty():
			clear_cell_surface(cell)
		else:
			set_cell_surface(cell, restore_surface_id, false)

	if not fire_to_clear.is_empty() or not steam_to_clear.is_empty() or not water_to_clear.is_empty() or not electrified_to_water.is_empty() or not ice_to_expire.is_empty():
		draw_base_map()

# ═══════════════════════════════════════════════════════════════
#  Highlight cells (with occlusion sorting)
# ═══════════════════════════════════════════════════════════════

func highlight_cells(cells: Array, color: Color) -> void:
	highlight_hexes(cells, color)

func highlight_move_tiered(tiered: Dictionary) -> void:
	var cells: Array = tiered.keys()
	highlight_cells(cells, COLOR_MOVE_PREVIEW)
