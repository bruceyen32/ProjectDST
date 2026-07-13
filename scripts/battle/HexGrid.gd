class_name HexGrid
extends Node2D

@onready var tile_container: Node2D = $TileContainer
@onready var highlight_layer: Node2D = $HighlightLayer

@export var hex_size: float = 20.0
@export var map_radius: int = 5
@export var elevation_step: int = 14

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

const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1),
	Vector2i(-1, 0), Vector2i(0, -1), Vector2i(1, -1),
]

var terrain_height: Dictionary = {}
var terrain_variant_map: Dictionary = {}
var obstacle_cells: Dictionary = {}
var blocked_cells: Dictionary = {}

var _hovered_cell: Vector2i = Vector2i(-999, -999)
var _highlight_polys: Array = []

func hex_to_world(hex: Vector2i) -> Vector2:
	var x = hex_size * 1.5 * hex.x
	var base_y = hex_size * (HALF_SQRT3 * hex.x + SQRT3 * hex.y)
	var y = base_y * ISO_SQUISH - get_hex_height(hex) * elevation_step
	return Vector2(x, y)

func world_to_hex(world: Vector2) -> Vector2i:
	var best: Vector2i = Vector2i.ZERO
	var best_dist := INF
	for hex in get_all_hexes():
		var d = hex_to_world(hex).distance_squared_to(world)
		if d < best_dist:
			best_dist = d
			best = hex
	return best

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
		terrain_height[hex] = clampi(height, 0, 6)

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

func remove_obstacle(hex: Vector2i) -> void:
	obstacle_cells.erase(hex)
	blocked_cells.erase(hex)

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

	var hexes = get_all_hexes()
	for hex in hexes:
		var h = get_hex_height(hex)
		var center = hex_to_world(hex)
		var verts = get_hex_vertices(center)

		var is_even = (hex.x + hex.y) % 2 == 0
		var color = _get_base_terrain_color(get_terrain_variant(hex), is_even)
		if is_obstacle(hex):
			color = Color(0.55, 0.55, 0.60, 1.0)
		color = color.lightened(h * 0.06)

		var poly = Polygon2D.new()
		poly.position = Vector2.ZERO
		poly.polygon = verts
		poly.color = color
		poly.z_index = _z_tile(hex, h)
		tile_container.add_child(poly)

		var line = Line2D.new()
		line.position = Vector2.ZERO
		line.points = verts
		line.closed = true
		line.width = 0.6
		line.default_color = Color(0.0, 0.0, 0.0, 0.25)
		line.z_index = _z_tile(hex, h)
		tile_container.add_child(line)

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
			if not is_valid_hex(n):
				_draw_perimeter_wall(hex, h, verts, i)
				continue
			var nh = get_hex_height(n)
			if h <= nh:
				continue

			var p1 = verts[i]
			var p2 = verts[(i + 1) % 6]
			var depth = float(h - nh) * elevation_step
			var wall_quad = PackedVector2Array([
				p1, p2,
				p2 + Vector2(0, depth),
				p1 + Vector2(0, depth),
			])

			var face = Polygon2D.new()
			face.polygon = wall_quad
			var base_color = _get_base_terrain_color(get_terrain_variant(hex), false)
			face.color = base_color.darkened(0.3)
			var wall_z = _z_tile(hex, h) - 1
			var n_z = _z_tile(n, nh)
			if n_z > wall_z:
				wall_z = n_z
			face.z_index = wall_z
			tile_container.add_child(face)

			for v in [p1, p2]:
				var vl = Line2D.new()
				vl.position = Vector2.ZERO
				vl.points = PackedVector2Array([v, v + Vector2(0, depth)])
				vl.width = 0.6
				vl.default_color = Color(0.0, 0.0, 0.0, 0.25)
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
	face.color = base_color.darkened(0.3)
	var wall_z = _z_tile(hex, h) - 1
	face.z_index = wall_z
	tile_container.add_child(face)

	for v in [p1, p2]:
		var vl = Line2D.new()
		vl.position = Vector2.ZERO
		vl.points = PackedVector2Array([v, v + Vector2(0, depth)])
		vl.width = 0.6
		vl.default_color = Color(0.0, 0.0, 0.0, 0.25)
		vl.z_index = wall_z
		tile_container.add_child(vl)

func _draw_obstacles() -> void:
	for hex in obstacle_cells.keys():
		_render_obstacle(hex)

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
		block.add_child(face)

	var outline = Line2D.new()
	outline.points = top_verts
	outline.closed = true
	outline.width = 1.2
	outline.default_color = Color(0.1, 0.1, 0.12, 0.9)
	block.add_child(outline)

	tile_container.add_child(block)

func clear_map() -> void:
	terrain_height.clear()
	terrain_variant_map.clear()
	obstacle_cells.clear()
	blocked_cells.clear()

func find_path(from_hex: Vector2i, to_hex: Vector2i) -> Array[Vector2i]:
	if from_hex == to_hex:
		return []
	if not is_valid_hex(to_hex) or not is_walkable(to_hex):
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
			if not is_walkable(n):
				continue
			var step_cost = 1
			if get_hex_height(n) > get_hex_height(current):
				step_cost = 2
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
	var reachable: Array[Vector2i] = []
	var best_cost: Dictionary = {origin: 0}
	var queue: Array = [[origin, 0]]

	while queue.size() > 0:
		var entry = queue.pop_front()
		var hex: Vector2i = entry[0]
		var cost: int = entry[1]

		if cost > 0 and not reachable.has(hex):
			reachable.append(hex)

		for n in get_neighbors(hex):
			if not is_walkable(n):
				continue
			var step_cost = 1
			if get_hex_height(n) > get_hex_height(hex):
				step_cost = 2
			var new_cost = cost + step_cost
			if new_cost > max_cost:
				continue
			if best_cost.has(n) and best_cost[n] <= new_cost:
				continue
			best_cost[n] = new_cost
			queue.append([n, new_cost])

	return reachable

func _z_tile(hex: Vector2i, h: int) -> int:
	var base_y = hex_size * (HALF_SQRT3 * hex.x + SQRT3 * hex.y) * ISO_SQUISH
	return roundi(base_y) + h * elevation_step

func _z_face(hex: Vector2i, h: int) -> int:
	return _z_tile(hex, h) - 1

func _z_obstacle(hex: Vector2i, h: int) -> int:
	return _z_tile(hex, h) + 10

func highlight_hexes(hexes: Array[Vector2i], color: Color) -> void:
	clear_highlights()
	for hex in hexes:
		var center = hex_to_world(hex)
		var verts = get_hex_vertices(center)
		var poly = Polygon2D.new()
		poly.polygon = verts
		poly.color = color
		poly.z_index = _z_tile(hex, get_hex_height(hex)) + 5
		highlight_layer.add_child(poly)
		_highlight_polys.append(poly)

func clear_highlights() -> void:
	for p in _highlight_polys:
		if is_instance_valid(p):
			p.queue_free()
	_highlight_polys.clear()
