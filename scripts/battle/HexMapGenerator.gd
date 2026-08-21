class_name HexMapGenerator
extends RefCounted

var map_radius: int = 5
var max_elevation: int = 2
var hill_density: float = 1.0
## Optional map-wide base terrain.  When set, random maps use this single
## terrain identity instead of scattering several terrain variants.
var terrain_theme: String = ""
## Blob growth strength (0.2 = tiny specks, 1.0 = max spread).
## Derived from hill_dispersion: high dispersion → low strength → scattered.
var blob_strength: float = 0.5
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _height_map: Dictionary = {}
var _terrain_map: Dictionary = {}

func generate() -> Dictionary:
	_rng.randomize()
	_height_map.clear()
	_terrain_map.clear()

	_generate_height()
	_assign_terrain()

	return {
		"height": _height_map.duplicate(),
		"terrain": _terrain_map.duplicate(),
	}

func _get_all_hexes() -> Array:
	var result: Array = []
	for q in range(-map_radius, map_radius + 1):
		var r1 = maxi(-map_radius, -q - map_radius)
		var r2 = mini(map_radius, -q + map_radius)
		for r in range(r1, r2 + 1):
			result.append(Vector2i(q, r))
	return result

func _get_neighbors(hex: Vector2i) -> Array:
	var dirs = [
		Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, -1),
		Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, 1),
	]
	var result: Array = []
	for d in dirs:
		var n = hex + d
		if abs(n.x) + abs(n.y) + abs(-n.x - n.y) <= map_radius * 2:
			result.append(n)
	return result

func _generate_height() -> void:
	var hexes = _get_all_hexes()

	var hill_seeds: Array = []
	var num_hills = ceili(hill_density * 4)
	for _i in range(num_hills):
		var idx = _rng.randi_range(0, hexes.size() - 1)
		hill_seeds.append(hexes[idx])

	for hex in hexes:
		_height_map[hex] = 0

	for seed in hill_seeds:
		_grow_blob(seed, blob_strength)

	for hex in hexes:
		var h = int(_height_map.get(hex, 0))
		_height_map[hex] = clampi(h, 0, max_elevation)

	var extra = _rng.randi_range(1, 3)
	for _i in range(extra):
		var idx = _rng.randi_range(0, hexes.size() - 1)
		var peak = hexes[idx]
		_height_map[peak] = mini(max_elevation, int(_height_map.get(peak, 0)) + 1)
		for n in _get_neighbors(peak):
			var cur = int(_height_map.get(n, 0))
			_height_map[n] = clampi(cur + 1, 0, max_elevation)

func _grow_blob(center: Vector2i, strength: float) -> void:
	var queue: Array = [center]
	var visited: Dictionary = {center: true}
	var max_steps = ceili(6.0 * strength)

	for _step in range(max_steps):
		if queue.is_empty():
			break
		var current = queue.pop_front()
		var cur_h = int(_height_map.get(current, 0))
		_height_map[current] = cur_h + 1

		for n in _get_neighbors(current):
			if visited.has(n):
				continue
			if _rng.randf() < strength:
				visited[n] = true
				queue.append(n)

func _assign_terrain() -> void:
	var hexes = _get_all_hexes()
	var fixed_theme := terrain_theme.strip_edges().to_lower()
	if fixed_theme != "":
		for hex in hexes:
			_terrain_map[hex] = fixed_theme
		return
	for hex in hexes:
		var h = int(_height_map.get(hex, 0))
		if h == 0:
			if _rng.randf() < 0.15:
				_terrain_map[hex] = "sand"
			elif _rng.randf() < 0.1:
				_terrain_map[hex] = "brush"
			else:
				_terrain_map[hex] = "plains"
		elif h >= max_elevation and max_elevation >= 2:
			_terrain_map[hex] = "mountain"
		elif max_elevation >= 2 and h >= max_elevation - 1:
			var roll = _rng.randf()
			if roll < 0.4:
				_terrain_map[hex] = "mountain"
			elif roll < 0.7:
				_terrain_map[hex] = "brush"
			else:
				_terrain_map[hex] = "plains"
		else:
			if _rng.randf() < 0.3:
				_terrain_map[hex] = "brush"
			elif _rng.randf() < 0.1:
				_terrain_map[hex] = "sand"
			else:
				_terrain_map[hex] = "plains"
