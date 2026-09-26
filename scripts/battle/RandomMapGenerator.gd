## RandomMapGenerator.gd
## Generates a random LevelConfigData following ProjectDST level-design rules.
##
## Design constraints enforced (matching level-designer.agent.md):
##   • Player spawns placed in the lower half of the map (higher y index).
##   • Elevated terrain can appear anywhere on the map (no hard zone caps).
##   • Players may spawn on elevated plateaus if the connected island is large enough.
##   • Every height-band transition has at least one ramp connecting the levels.
##   • Obstacles are restricted to the mid-zone and are BFS-checked for connectivity.
##   • Enemy spawns placed in the upper 35 % (lower y values).

class_name RandomMapGenerator
extends RefCounted

const LevelTileDataScript = preload("res://scripts/battle/LevelTileData.gd")
const LevelSpawnDataScript = preload("res://scripts/battle/LevelSpawnData.gd")

## Map dimensions (cells).
var map_width: int = 10
var map_height: int = 10

## 0 = fully flat; 1–3 = maximum elevation band used.
var max_elevation: int = 2

## Baseline height added to every tile before writing. LevelConfigRuntime reads
## config.base_height so cells without explicit tiles also appear at this height.
var base_height: int = 0

## Whether obstacle tiles are allowed at all.
var allow_obstacles: bool = true
## Fraction (0.0–1.0) of eligible mid-map tiles that become obstacles.
var obstacle_density: float = 0.12

## Whether to auto-place ramps at height-band transitions.
var allow_ramps: bool = true

## Fraction (0.0–1.0) of passable tiles that receive a surface paint.
var surface_coverage: float = 0.25
## Surface IDs eligible for painting (strings matching resources/surfaces/).
## "none" entries are ignored during painting.
var allowed_surfaces: Array[String] = []

## 0.0 = fully scattered/random; 1.0 = maximum blob clustering.
## Affects obstacles (blob growth) and surface patches (contiguous same-type growth).
var cluster_strength: float = 0.5

## Hill count multiplier relative to default density (1.0 = baseline).
var hill_density: float = 1.0
## Optional map-wide base terrain forwarded to HexMapGenerator.  Empty keeps
## the editor and sandbox generator's existing mixed-terrain behaviour.
var terrain_theme: String = ""

## Hill dispersion (0.0 = tightly clustered plateaus, 1.0 = widely scattered).
## Controls minimum spacing between hill centres, reduces hill radii at high values,
## and allows isolated single-cell highlands by scaling down anti-isolation post-passes.
## High values → scattered small islands, possibly single cells.
## Low values → merged large plateaus (current/legacy behaviour).
var hill_dispersion: float = 0.5

## Valley (depression) count multiplier relative to default density.
## Generates dips that go below the base_height level.
## 0.0 = no valleys; 1.0 = same seed count as hills.
var valley_density: float = 0.3

## Ramp density (0.0–1.0) using UI semantics:
## 0.0 = no ramps, 0.5 = default ramps (one per island), 1.0 = maximum ramps.
var ramp_density: float = 0.5

## Probability (0.0–1.0) that a cell with 3 strictly-higher neighbours is raised one step.
var smooth_enclosed_chance: float = 0.70

## Cliff shaping controls:
## cliff_edge_density = fraction of highland cells considered for cliff carving.
## cliff_edge_chance  = chance to drop one adjacent side cell straight to height 0.
## These allow abrupt height jumps (e.g. 0 adjacent to 3).
var cliff_edge_density: float = 0.22
var cliff_edge_chance: float = 0.3

## Controls how abrupt adjacent height differences can be (0.0–1.0).
## High value: allows steep cliffs; disables smoothing and injects cliff-cuts.
## Low value:  smooths terrain aggressively and erodes isolated peaks.
## This parameter overrides smooth_enclosed_chance / cliff_edge_density / cliff_edge_chance
## at generation time, so those fields act as internal implementation details.
var cliffiness: float = 0.3

## Unit IDs (team == 0) to place as player spawns.
var player_unit_ids: Array[String] = []
## Unit IDs (team == 1) to place as enemy spawns.
var enemy_unit_ids: Array[String] = []

## Attack direction for spawn zone layout.
## 0=S→N  1=N→S  2=W→E  3=E→W  4=SW→NE  5=NE→SW  6=SE→NW  7=NW→SE  8=Random(scatter)
const ATTACK_DIR_S_N   : int = 0  ## Player spawns at bottom, attacks upward.
const ATTACK_DIR_N_S   : int = 1  ## Player spawns at top, attacks downward.
const ATTACK_DIR_W_E   : int = 2  ## Player spawns at left, attacks rightward.
const ATTACK_DIR_E_W   : int = 3  ## Player spawns at right, attacks leftward.
const ATTACK_DIR_SW_NE : int = 4  ## Player spawns at SW corner.
const ATTACK_DIR_NE_SW : int = 5  ## Player spawns at NE corner.
const ATTACK_DIR_SE_NW : int = 6  ## Player spawns at SE corner.
const ATTACK_DIR_NW_SE : int = 7  ## Player spawns at NW corner.
const ATTACK_DIR_RANDOM: int = 8  ## Random direction; enemies scatter everywhere outside player zone.
var attack_direction: int = ATTACK_DIR_RANDOM

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Hex mode: when true, uses 6-direction connectivity and outputs hex-format data.
var hex_mode: bool = false

const DIRS_4: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
const DIRS_6: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, -1), Vector2i(-1, 1),
]

func _dirs() -> Array:
	return DIRS_6 if hex_mode else DIRS_4

static func _hex_manhattan(dx: int, dy: int) -> int:
	return (abs(dx) + abs(dy) + abs(dx + dy)) / 2

func _blob_dist(dx: int, dy: int) -> int:
	return _hex_manhattan(dx, dy) if hex_mode else abs(dx) + abs(dy)

## Check whether two cells are adjacent (4-dir or 6-dir depending on mode).
func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	var dx = abs(a.x - b.x)
	var dy = abs(a.y - b.y)
	if hex_mode:
		return _hex_manhattan(dx, dy) == 1
	return dx + dy == 1
# 2-D arrays indexed as [x][y].
var _height_map: Array = []
var _tile_type_map: Array = []
var _surface_map: Array = []
var _terrain_variant_map: Array = []
var _ramp_dir_map: Array = []
var _forbidden_ramp_cells: Dictionary = {}
var _resolved_direction: int = 0  ## Resolved from attack_direction at the start of each run.

# ── Public API ────────────────────────────────────────────────────────────────

func generate() -> LevelConfigData:
	var config := LevelConfigData.new()
	var attempt: int = 0
	while true:
		attempt += 1
		_rng.randomize()
		_resolve_attack_direction()
		config.regions.clear()
		config.tiles.clear()
		config.player_spawns.clear()
		config.enemy_spawns.clear()

		_init_maps()
		_generate_height_map()
		_place_obstacles()
		_place_ramps()
		if _ensure_spawn_zone_connectivity():
			break
		push_warning("[RNG] generate(): connectivity failed, regenerating (attempt %d)." % attempt)
		if attempt >= 20:
			push_error("[RNG] generate(): gave up after 20 attempts, using last result.")
			break

	_assign_surfaces()
	config.base_height = base_height

	if hex_mode:
		var mr: int = _get_hex_radius()
		config.map_radius = mr
		var region := LevelRegionData.new()
		region.from_cell = Vector2i(-mr, -mr)
		region.to_cell = Vector2i(mr, mr)
		region.terrain_variant = "plains"
		config.regions.append(region)
	else:
		config.map_size = Vector2i(map_width, map_height)

	_write_tiles_to_config(config)
	_place_spawns(config)
	return config

## Rebuild terrain + obstacles only.
## Clears all tiles/spawns and writes fresh height/obstacle tiles.
## Apply generated height + terrain directly to a HexGrid, bypassing LevelConfigData.
## Mirrors the proven HexTestScene approach: clear -> set_hex_height -> draw.
func apply_hex_terrain_direct(hex_grid) -> void:
	if not hex_mode:
		return
	var mr: int = _get_hex_radius()
	hex_grid.clear_map()
	hex_grid.map_radius = mr
	hex_grid.elevation_step = 14
	hex_grid.hex_size = 20

	var mid: int = maxi(map_width, map_height) / 2
	for x in range(map_width):
		for y in range(map_height):
			var q: int = x - mid
			var r: int = y - mid
			if not hex_grid.is_valid_hex(Vector2i(q, r)):
				continue
			var h: int = _height_map[x][y]
			var tv: String = _terrain_variant_map[x][y]
			var hex: Vector2i = Vector2i(q, r)
			hex_grid.set_hex_height(hex, clampi(h, 0, max_elevation))
			hex_grid.set_terrain_variant(hex, tv)
			# Apply surface
			var surf: String = _surface_map[x][y]
			if surf != "none" and not surf.is_empty():
				hex_grid.set_cell_surface(hex, surf)
			# Obstacles
			if _tile_type_map[x][y] == LevelTileDataScript.TileType.OBSTACLE:
				hex_grid.set_obstacle(hex)
	hex_grid.configure_forest_intrusions()
	hex_grid.draw_base_map()

func apply_new_terrain(config: LevelConfigData) -> void:
	_rng.randomize()
	_resolve_attack_direction()
	config.regions.clear()
	config.tiles.clear()
	config.player_spawns.clear()
	config.enemy_spawns.clear()
	_init_maps()
	_generate_height_map()
	_place_obstacles()
	config.base_height = base_height

	if hex_mode:
		var mr: int = _get_hex_radius()
		config.map_radius = mr
		var region := LevelRegionData.new()
		region.from_cell = Vector2i(-mr, -mr)
		region.to_cell = Vector2i(mr, mr)
		region.terrain_variant = "plains"
		config.regions.append(region)
	else:
		config.map_size = Vector2i(map_width, map_height)

	_write_tiles_to_config(config)
	_place_spawns(config)

## Re-randomize surfaces without touching terrain or ramps.
func apply_new_surfaces(config: LevelConfigData) -> void:
	_rng.randomize()
	if hex_mode:
		var mr: int = config.map_radius
		map_width = mr * 2 + 1
		map_height = mr * 2 + 1
	else:
		map_width  = config.map_size.x
		map_height = config.map_size.y
	_load_maps_from_config(config)
	for x in range(map_width):
		for y in range(map_height):
			_surface_map[x][y] = "none"
	_assign_surfaces()
	_merge_surfaces_to_config(config)

## Clear existing ramps and re-place them using heights read from config.
func apply_new_ramps(config: LevelConfigData) -> void:
	_rng.randomize()
	if hex_mode:
		return
	map_width  = config.map_size.x
	map_height = config.map_size.y
	_load_maps_from_config(config)
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] == LevelTileDataScript.TileType.RAMP:
				_tile_type_map[x][y] = LevelTileDataScript.TileType.NORMAL
				_ramp_dir_map[x][y] = Vector2i.ZERO
	_place_ramps()
	_merge_ramps_to_config(config)

# ── Initialise maps ───────────────────────────────────────────────────────────

func _init_maps() -> void:
	_height_map = []
	_tile_type_map = []
	_surface_map = []
	_terrain_variant_map = []
	_ramp_dir_map = []
	_forbidden_ramp_cells = {}
	for x in range(map_width):
		var hcol: Array = []
		var tcol: Array = []
		var scol: Array = []
		var vcol: Array = []
		var rcol: Array = []
		for _y in range(map_height):
			hcol.append(0)
			tcol.append(LevelTileDataScript.TileType.NORMAL)
			scol.append("none")
			vcol.append("plains")
			rcol.append(Vector2i.ZERO)
		_height_map.append(hcol)
		_tile_type_map.append(tcol)
		_surface_map.append(scol)
		_terrain_variant_map.append(vcol)
		_ramp_dir_map.append(rcol)

# ── Height generation ─────────────────────────────────────────────────────────

const HexMapGenScript = preload("res://scripts/battle/HexMapGenerator.gd")

## Returns the hex radius that fits in the current map buffer.
## In hex mode the buffer is a square W×H that maps to axial hex coords via q = x - mid, r = y - mid.
## Valid hex coordinates must satisfy abs(q)+abs(r)+abs(-q-r) <= 2*radius.
## The maximum hex q/r that fits in the buffer is (min(W,H)-1)/2.
func _get_hex_radius() -> int:
	return maxi(1, (mini(map_width, map_height) - 1) / 2)

func _generate_height_map() -> void:
	if max_elevation <= 0:
		return

	if hex_mode:
		_generate_hex_height_map()
		return

	# ── Iso-mode: concentric blob hills (legacy) ──────────────────────
	var hill_max_y: int  = map_height - 1

	var baseline: int = maxi(2, (map_width * map_height) / 18)
	var num_hills: int = maxi(1, int(baseline * hill_density))
	var max_dim: int = maxi(map_width, map_height)
	var min_spacing: int = maxi(2, int(lerpf(2.0, floorf(max_dim * 0.33), clampf(hill_dispersion, 0.0, 1.0))))
	var hill_centers: Array[Vector2i] = []
	for _b in range(num_hills * 5):
		if hill_centers.size() >= num_hills:
			break
		var cx: int    = _rng.randi_range(0, map_width - 1)
		var cy: int    = _rng.randi_range(0, hill_max_y)
		var candidate := Vector2i(cx, cy)
		if not _is_valid_cell(candidate):
			continue
		var too_close := false
		for placed: Vector2i in hill_centers:
			var dq := candidate.x - placed.x
			var dr := candidate.y - placed.y
			if hex_mode:
				if (abs(dq) + abs(dr) + abs(dq + dr)) / 2 <= min_spacing:
					too_close = true
					break
			else:
				if absi(dq) <= min_spacing and absi(dr) <= min_spacing:
					too_close = true
					break
		if too_close:
			continue
		hill_centers.append(candidate)
		var peak: int  = _rng.randi_range(1, max_elevation)
		var radius_min: int = int(round(lerpf(2.0, 1.0, clampf(hill_dispersion, 0.0, 1.0))))
		var radius_max_frac: float = clampf(1.0 - hill_dispersion * 0.7, 0.25, 1.0)
		var max_radius: int = maxi(radius_min, int(floor(float(mini(map_width, map_height)) / 3.0 * radius_max_frac)))
		var radius: int = _rng.randi_range(radius_min, max_radius)
		_apply_hill_blob(cx, cy, radius, peak)

	# Fix pits and concavities produced by overlapping blobs.
	_smooth_enclosed_cells()
	# Add abrupt cuts so terrain is not always concentric/cake-like.
	_inject_cliff_edges()

	# ── Valley / depression pass ─────────────────────────────────────────────
	# Generates relative-negative dips. After +base_height in _write_tiles_to_config,
	# these become terrain below the base level (minimum absolute height = -1).
	if valley_density > 0.0:
		# Maximum dig depth in relative terms so absolute floor stays at -1.
		var max_depth: int = base_height + 1
		var rel_min: int   = -max_depth
		var num_valleys: int = maxi(1, int(baseline * valley_density))
		for _b in range(num_valleys):
			var cx: int    = _rng.randi_range(0, map_width - 1)
			var cy: int    = _rng.randi_range(0, map_height - 1)
			var radius_min: int = int(round(lerpf(2.0, 1.0, clampf(hill_dispersion, 0.0, 1.0))))
			var radius_max_frac: float = clampf(1.0 - hill_dispersion * 0.7, 0.25, 1.0)
			var max_radius: int = maxi(radius_min, int(floor(float(mini(map_width, map_height)) / 3.0 * radius_max_frac)))
			var radius: int = _rng.randi_range(radius_min, max_radius)
			var depth: int  = _rng.randi_range(1, max_depth)
			for dx in range(-radius, radius + 1):
				for dy in range(-radius, radius + 1):
					var nx: int = cx + dx
					var ny: int = cy + dy
					if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
						continue
					var drop: int = maxi(0, depth - _blob_dist(dx, dy))
					if drop == 0:
						continue
					var new_h: int = _height_map[nx][ny] - drop
					_height_map[nx][ny] = maxi(new_h, rel_min)

	# ── Cliffiness post-processing (iso-mode only) ────────────────────
	_apply_cliffiness(clampf(cliffiness, 0.0, 1.0))
	_expand_lonely_highland_cells()

func _generate_hex_height_map() -> void:
	var hex_radius: int = _get_hex_radius()
	var hgen := HexMapGenScript.new()
	hgen.map_radius  = hex_radius
	hgen.max_elevation = max_elevation
	hgen.hill_density  = hill_density
	hgen.blob_strength = clampf(1.0 - hill_dispersion * 0.7, 0.2, 1.0)
	hgen.terrain_theme = terrain_theme

	var data = hgen.generate()
	var hex_heights: Dictionary = data["height"]
	var hex_terrain: Dictionary = data["terrain"]

	var mid: int = maxi(map_width, map_height) / 2
	for hx in hex_heights.keys():
		var q: int = int(hx.x)
		var r: int = int(hx.y)
		var bx: int = q + mid
		var by: int = r + mid
		if bx < 0 or bx >= map_width or by < 0 or by >= map_height:
			continue
		_height_map[bx][by] = clampi(int(hex_heights[hx]), 0, max_elevation)
		_terrain_variant_map[bx][by] = String(hex_terrain.get(hx, "plains"))

func _apply_hill_blob(cx: int, cy: int, radius: int, peak: int) -> void:
	var plateau_radius: int = maxi(1, int(round(float(radius) * 0.45)))
	var peak_span: int = maxi(1, radius - plateau_radius)
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var nx: int = cx + dx
			var ny: int = cy + dy
			if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
				continue

			var dist: int = _blob_dist(dx, dy)
			if dist > radius:
				continue

			var height_value: int = 1
			if peak > 1:
				var progress: float = float(maxi(0, dist - plateau_radius)) / float(peak_span)
				progress = clampf(progress, 0.0, 1.0)
				var extra_levels: int = int(round((1.0 - progress) * float(peak - 1)))
				height_value += extra_levels

			if height_value > _height_map[nx][ny]:
				_height_map[nx][ny] = mini(height_value, max_elevation)

func _expand_lonely_highland_cells() -> void:
	# At high dispersion (>0.8), allow isolated single-cell highlands by skipping expansion.
	# At low dispersion (<0.2), always expand (current behaviour: minimum feature = pair).
	# Between 0.2-0.8: gradual transition.
	var expand_prob: float = clampf(1.0 - hill_dispersion * 1.25, 0.0, 1.0)
	if expand_prob <= 0.0:
		return

	var dirs = _dirs()
	var expansions: Array[Dictionary] = []
	for x in range(map_width):
		for y in range(map_height):
			var h: int = _height_map[x][y]
			if h <= 0:
				continue

			if _rng.randf() > expand_prob:
				continue

			var cell: Vector2i = Vector2i(x, y)
			var high_neighbours: int = 0
			var flat_candidates: Array[Vector2i] = []
			for dir in dirs:
				var nb: Vector2i = cell + dir
				if not _is_valid_cell(nb):
					continue
				var nb_h: int = _height_map[nb.x][nb.y]
				if nb_h > 0:
					high_neighbours += 1
				elif nb_h == 0 and _tile_type_map[nb.x][nb.y] != LevelTileDataScript.TileType.OBSTACLE:
					flat_candidates.append(nb)

			if high_neighbours > 0 or flat_candidates.is_empty():
				continue

			var target: Vector2i = flat_candidates[_rng.randi_range(0, flat_candidates.size() - 1)]
			expansions.append({"cell": target, "height": maxi(1, h)})

	for expansion in expansions:
		var target_cell: Vector2i = expansion["cell"]
		var target_height: int = int(expansion["height"])
		if _height_map[target_cell.x][target_cell.y] == 0:
			_height_map[target_cell.x][target_cell.y] = mini(target_height, max_elevation)

# ── Obstacle placement ────────────────────────────────────────────────────────

## cluster_strength = 0 → random scatter.
## cluster_strength > 0 → blob-growth from fewer seeds to desired density.

## Rule 1 – all 4 valid neighbours strictly higher: raise to min(neighbours), capped at max_elevation.
## Rule 2 – exactly 3 neighbours strictly higher: raise one step with smooth_enclosed_chance.
## Two passes allow already-raised cells to influence their neighbours.
## At high hill_dispersion, Rule 2 is scaled down to keep hills separate.
func _smooth_enclosed_cells() -> void:
	var dirs = _dirs()
	var merge_chance: float = smooth_enclosed_chance * clampf(1.0 - hill_dispersion, 0.0, 1.0)

	for _pass in range(2):
		for x in range(map_width):
			for y in range(map_height):
				var h: int = _height_map[x][y]
				var higher_count: int = 0
				var valid_nb: int = 0
				var min_higher: int = max_elevation + 1

				for dir in dirs:
					var nx: int = x + dir.x
					var ny: int = y + dir.y
					if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
						continue
					valid_nb += 1
					var nh: int = _height_map[nx][ny]
					if nh > h:
						higher_count += 1
						min_higher = mini(min_higher, nh)

				if valid_nb >= 3 and higher_count == valid_nb:
					# All reachable neighbours strictly higher → raise to their minimum.
					_height_map[x][y] = mini(min_higher, max_elevation)
				elif higher_count == 3 and _rng.randf() < merge_chance:
					# Exactly 3 neighbours higher → probabilistically raise one step.
					_height_map[x][y] = mini(h + 1, max_elevation)

## Erode isolated height peaks: if a cell is higher than ALL its valid neighbours by 2+,
## reduce it by one step. Used at low cliffiness to produce gentler slope transitions.
func _erode_height_peaks() -> void:
	var dirs = _dirs()
	for x in range(map_width):
		for y in range(map_height):
			var h: int = _height_map[x][y]
			if h <= 0:
				continue  # Only erode above the valley floor.
			var has_nb: bool = false
			var all_low: bool = true
			for dir in dirs:
				var nx: int = x + dir.x
				var ny: int = y + dir.y
				if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
					continue
				has_nb = true
				if _height_map[nx][ny] >= h - 1:
					all_low = false
					break
			# Reduce only if every neighbour is ≥ 2 steps below this cell.
			if has_nb and all_low:
				_height_map[x][y] = h - 1

## Apply cliffiness as a post-processing pass over the fully generated height map.
## c = 1.0: each connected region of elevated/depressed cells is plateau-ified to its extremum.
## c = 0.0: isolated single-cell non-baseline cells are guaranteed to be removed.
func _apply_cliffiness(c: float) -> void:
	var dirs = _dirs()

	# ── Pass 1: Plateau-ification ─────────────────────────────────────
	# BFS-flood-fill each connected block of elevated (h>0) or depressed (h<0) cells.
	# Each block is pulled toward its height extremum proportional to c.
	if c > 0.0:
		var visited: Dictionary = {}
		for x in range(map_width):
			for y in range(map_height):
				var start := Vector2i(x, y)
				if visited.has(start):
					continue
				var h: int = _height_map[x][y]
				if h == 0:
					visited[start] = true
					continue
				var is_high: bool = h > 0
				var component: Array = []
				var queue: Array = [start]
				visited[start] = true
				while not queue.is_empty():
					var curr: Vector2i = queue.pop_front()
					component.append(curr)
					for dir in dirs:
						var nb: Vector2i = curr + dir
						if nb.x < 0 or nb.x >= map_width or nb.y < 0 or nb.y >= map_height:
							continue
						if visited.has(nb):
							continue
						var nh: int = _height_map[nb.x][nb.y]
						# Only expand into cells of the same polarity (both high or both low).
						if nh == 0 or (nh > 0) != is_high:
							continue
						visited[nb] = true
						queue.append(nb)
				# Find extremum of this component (peak for high, floor for low).
				var extremum: int = _height_map[component[0].x][component[0].y]
				for cc in component:
					var ch: int = _height_map[cc.x][cc.y]
					extremum = maxi(extremum, ch) if is_high else mini(extremum, ch)
				# Each cell independently snaps to the extremum with probability c.
				# This avoids integer rounding thresholds and gives a true gradient.
				for cc in component:
					if _rng.randf() < c:
						_height_map[cc.x][cc.y] = extremum

	# ── Pass 2: Isolated-cell removal ──────────────────────────────────
	# A cell is isolated when all its valid neighbours are at h==0.
	# removal_chance scales from 1.0 (c=0) to 0.0 (c=1).
	# Additionally, hill_dispersion reduces removal: at high dispersion, isolated
	# single-cell highlands are kept even at low cliffiness.
	var dispersion_factor: float = clampf(1.0 - hill_dispersion, 0.0, 1.0)
	var removal_chance: float = (1.0 - c) * dispersion_factor
	if removal_chance > 0.0:
		for x in range(map_width):
			for y in range(map_height):
				var h: int = _height_map[x][y]
				if h == 0:
					continue
				var isolated: bool = true
				for dir in dirs:
					var nx: int = x + dir.x
					var ny: int = y + dir.y
					if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
						continue
					if _height_map[nx][ny] != 0:
						isolated = false
						break
				if isolated and _rng.randf() < removal_chance:
					_height_map[x][y] = 0

## Carve cliff-like edges by forcing selected side neighbours of highland cells to height 0.
## This intentionally allows abrupt discontinuities such as 3-to-0 adjacency.
func _inject_cliff_edges() -> void:
	if max_elevation < 2:
		return
	if cliff_edge_density <= 0.0 or cliff_edge_chance <= 0.0:
		return

	var high_cells: Array = []
	for x in range(map_width):
		for y in range(map_height):
			if _height_map[x][y] >= 2:
				high_cells.append(Vector2i(x, y))
	if high_cells.is_empty():
		return

	_shuffle(high_cells)
	var target_cuts: int = maxi(1, int(high_cells.size() * cliff_edge_density))
	var cuts_done: int = 0
	var dirs = _dirs()

	for cell in high_cells:
		if cuts_done >= target_cuts:
			break
		if _rng.randf() > cliff_edge_chance:
			continue

		var dirs_local: Array = dirs.duplicate()
		_shuffle(dirs_local)
		for dir in dirs_local:
			var nb: Vector2i = cell + dir
			if not _is_valid_cell(nb):
				continue
			# Skip already-flat cells and avoid over-cutting around obstacles.
			if _height_map[nb.x][nb.y] == 0:
				continue
			if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
				continue
			# Do not raise valley cells back to 0.
			if _height_map[nb.x][nb.y] <= 0:
				continue
			_height_map[nb.x][nb.y] = 0
			cuts_done += 1
			break

func _place_obstacles() -> void:
	if not allow_obstacles:
		return

	var dirs = _dirs()
	# Mid-zone: cells with zone_score between 0.35 and 0.65.
	# Works for all attack directions and both iso/hex modes.
	const MID_ZONE_LO: float = 0.35
	const MID_ZONE_HI: float = 0.65

	# Collect eligible flat cells in the mid zone.
	var eligible: Array = []
	for x in range(map_width):
		for y in range(map_height):
			if _height_map[x][y] != 0:
				continue
			var zs: float = _cell_zone_score(Vector2i(x, y))
			if zs < MID_ZONE_LO or zs > MID_ZONE_HI:
				continue
			eligible.append(Vector2i(x, y))

	var target_count: int = int(eligible.size() * obstacle_density)
	if target_count <= 0 or eligible.is_empty():
		return

	_shuffle(eligible)

	if cluster_strength <= 0.0:
		# Pure random scatter.
		for i in range(mini(target_count, eligible.size())):
			var c: Vector2i = eligible[i]
			_tile_type_map[c.x][c.y] = LevelTileDataScript.TileType.OBSTACLE
			_terrain_variant_map[c.x][c.y] = "wall"
	else:
		# Blob growth: place fewer seeds, then grow outward.
		var seed_fraction: float = lerpf(0.6, 0.1, cluster_strength)
		var seed_count: int = maxi(1, int(target_count * seed_fraction))
		var placed: int = 0
		var grow_queue: Array = []

		for i in range(mini(seed_count, eligible.size())):
			var c: Vector2i = eligible[i]
			_tile_type_map[c.x][c.y] = LevelTileDataScript.TileType.OBSTACLE
			_terrain_variant_map[c.x][c.y] = "wall"
			grow_queue.append(c)
			placed += 1

		var grow_prob: float = cluster_strength * 0.85
		while placed < target_count and not grow_queue.is_empty():
			var cur: Vector2i = grow_queue.pop_front()
			for dir in dirs:
				if placed >= target_count:
					break
				var nb := Vector2i(cur.x + dir.x, cur.y + dir.y)
				if not _is_valid_cell(nb):
					continue
				var zs: float = _cell_zone_score(nb)
				if zs < MID_ZONE_LO or zs > MID_ZONE_HI:
					continue
				if _tile_type_map[nb.x][nb.y] != LevelTileDataScript.TileType.NORMAL:
					continue
				if _height_map[nb.x][nb.y] != 0:
					continue
				if _rng.randf() < grow_prob:
					_tile_type_map[nb.x][nb.y] = LevelTileDataScript.TileType.OBSTACLE
					_terrain_variant_map[nb.x][nb.y] = "wall"
					grow_queue.append(nb)
					placed += 1

	_fix_blocked_corridors()

## BFS from any passable cell in the player zone.
## If the enemy zone becomes unreachable, carve a centre corridor to reconnect.
func _fix_blocked_corridors() -> void:
	# Find a passable cell in the player zone (zone_score < 0.3).
	var start := Vector2i(-1, -1)
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] == LevelTileDataScript.TileType.OBSTACLE:
				continue
			if not _is_valid_cell(Vector2i(x, y)):
				continue
			if _cell_zone_score(Vector2i(x, y)) < 0.3:
				start = Vector2i(x, y)
				break
		if start != Vector2i(-1, -1):
			break
	if start == Vector2i(-1, -1):
		return

	var visited: Dictionary = {}
	var queue: Array = [start]
	visited[start] = true
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		var dirs = _dirs()
		for nb_dir in dirs:
			var nb: Vector2i = cur + nb_dir
			if not _is_valid_cell(nb):
				continue
			if visited.has(nb):
				continue
			if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
				continue
			visited[nb] = true
			queue.append(nb)

	# Check if any cell in the enemy zone (zone_score > 0.7) was reached.
	var enemy_reached := false
	for cell in visited.keys():
		if _cell_zone_score(cell) > 0.7:
			enemy_reached = true
			break

	if not enemy_reached:
		# Carve the centre column (or hex centre axis) clear.
		var mid_x: int = map_width / 2
		for y in range(map_height):
			if _is_valid_cell(Vector2i(mid_x, y)):
				_tile_type_map[mid_x][y] = LevelTileDataScript.TileType.NORMAL
				if _terrain_variant_map[mid_x][y] == "wall":
					_terrain_variant_map[mid_x][y] = "plains"

# ── Ramp placement ────────────────────────────────────────────────────────────
## BFS-flood each contiguous island at height h (h > 0).
## For each island collect border cells at h-1; pick exactly ONE mandatory ramp.
## No extras — keeps terrain clean; manual editing can add more.

func _place_ramps() -> void:
	if hex_mode:
		return
	_clear_all_ramps()
	_place_ramps_core()
	_prune_invalid_ramps()
	_repair_large_passable_regions()
	_prune_invalid_ramps()
	_resolve_ramp_diagonal_pinches()

func _place_ramps_core() -> void:
	if not allow_ramps or ramp_density <= 0.0:
		return

	var dirs = _dirs()
	var mandatory_prob: float = 1.0
	var extra_prob: float = 0.0
	if ramp_density < 0.5:
		mandatory_prob = ramp_density / 0.5
	else:
		extra_prob = (ramp_density - 0.5) / 0.5

	# island_visited ensures each cell is processed only once across all heights.
	var island_visited: Dictionary = {}

	for start_x in range(map_width):
		for start_y in range(map_height):
			var h: int = _height_map[start_x][start_y]
			if h == 0:
				continue
			var start_cell := Vector2i(start_x, start_y)
			if island_visited.has(start_cell):
				continue
			if _tile_type_map[start_x][start_y] == LevelTileDataScript.TileType.OBSTACLE:
				island_visited[start_cell] = true
				continue

			# BFS: gather all passable cells connected at the same height h.
			var island: Array = []
			var queue: Array = [start_cell]
			island_visited[start_cell] = true
			while not queue.is_empty():
				var cur: Vector2i = queue.pop_front()
				island.append(cur)
				for dir in dirs:
					var nb := Vector2i(cur.x + dir.x, cur.y + dir.y)
					if nb.x < 0 or nb.x >= map_width or nb.y < 0 or nb.y >= map_height:
						continue
					if island_visited.has(nb):
						continue
					if _height_map[nb.x][nb.y] != h:
						continue
					if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
						island_visited[nb] = true
						continue
					island_visited[nb] = true
					queue.append(nb)

			# Independent 1-cell peak (4 sides lower) should not auto-create ramps.
			if island.size() == 1 and _is_isolated_peak(island[0], h):
				continue

			# Collect ramp candidates: passable cell at h-1 adjacent to this island.
			var ramp_seen: Dictionary = {}
			var ramp_candidates: Array = []
			for island_cell in island:
				for dir in dirs:
					var nb := Vector2i(island_cell.x + dir.x, island_cell.y + dir.y)
					if nb.x < 0 or nb.x >= map_width or nb.y < 0 or nb.y >= map_height:
						continue
					if _height_map[nb.x][nb.y] != h - 1:
						continue
					if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
						continue
					var uphill_dir: Vector2i = island_cell - nb
					var key: String = "%d,%d:%d,%d" % [nb.x, nb.y, uphill_dir.x, uphill_dir.y]
					if ramp_seen.has(key):
						continue
					if _forbidden_ramp_cells.has(nb):
						continue
					if not _is_valid_ramp_candidate(nb, uphill_dir):
						continue
					ramp_seen[key] = true
					ramp_candidates.append({"cell": nb, "dir": uphill_dir})

			if ramp_candidates.is_empty():
				continue
			_shuffle(ramp_candidates)

			# 0–50 %: interpolate mandatory-ramp probability (0 -> none, 50 -> always).
			# 50–100 %: keep mandatory ramp and increase extra ramps to all candidates.
			var chosen_cell := Vector2i(-1, -1)
			if _rng.randf() < mandatory_prob:
				for candidate in ramp_candidates:
					var cell: Vector2i = candidate["cell"]
					var dir: Vector2i = candidate["dir"]
					if _tile_type_map[cell.x][cell.y] == LevelTileDataScript.TileType.RAMP:
						continue
					# Candidates were pre-collected; placement order can make them stale.
					# Revalidate against the current ramp layout before committing.
					if not _is_valid_ramp_candidate(cell, dir):
						continue
					_place_ramp(cell, dir)
					chosen_cell = cell
					break

			if extra_prob > 0.0:
				for candidate in ramp_candidates:
					var cell: Vector2i = candidate["cell"]
					var dir: Vector2i = candidate["dir"]
					if cell == chosen_cell:
						continue
					if _tile_type_map[cell.x][cell.y] == LevelTileDataScript.TileType.RAMP:
						continue
					if _rng.randf() < extra_prob:
						if not _is_valid_ramp_candidate(cell, dir):
							continue
						_place_ramp(cell, dir)

func _repair_large_passable_regions() -> void:
	var attempts: int = 0
	while attempts < 8:
		attempts += 1
		var current_gap_count: int = _count_large_passable_gaps()
		if current_gap_count <= 0:
			return
		if not _ban_best_splitting_ramp(current_gap_count):
			return

func _count_large_passable_gaps() -> int:
	var components: Array = _get_passable_components()
	if components.size() <= 1:
		return 0
	var largest_size: int = 0
	var largest_index: int = -1
	for i in range(components.size()):
		var size: int = components[i]["size"]
		if size > largest_size:
			largest_size = size
			largest_index = i
	if largest_index < 0:
		return 0
	var gaps: int = 0
	for i in range(components.size()):
		if i == largest_index:
			continue
		if int(components[i]["size"]) > 9:
			gaps += 1
	return gaps

func _get_passable_components() -> Array:
	var components: Array = []
	var visited: Dictionary = {}
	var dirs = _dirs()
	for x in range(map_width):
		for y in range(map_height):
			var start := Vector2i(x, y)
			if visited.has(start):
				continue
			if not _is_passable_cell(start):
				continue
			var queue: Array = [start]
			visited[start] = true
			var cells: Array = []
			while not queue.is_empty():
				var cur: Vector2i = queue.pop_front()
				cells.append(cur)
				for dir in dirs:
					var nb: Vector2i = cur + dir
					if not _is_valid_cell(nb):
						continue
					if visited.has(nb):
						continue
					if not _is_passable_cell(nb):
						continue
					if not _can_traverse_sim(cur, nb):
						continue
					visited[nb] = true
					queue.append(nb)
			components.append({"size": cells.size(), "cells": cells})
	return components

func _is_passable_cell(cell: Vector2i) -> bool:
	if not _is_valid_cell(cell):
		return false
	return _tile_type_map[cell.x][cell.y] != LevelTileDataScript.TileType.OBSTACLE

func _ban_best_splitting_ramp(current_gap_count: int) -> bool:
	var snapshot: Array = _snapshot_ramps()
	var original_forbidden: Dictionary = _forbidden_ramp_cells.duplicate()
	for ramp in snapshot:
		var cell: Vector2i = ramp["cell"]
		_forbidden_ramp_cells = original_forbidden.duplicate()
		_forbidden_ramp_cells[cell] = true
		_restore_ramps(snapshot)
		_clear_all_ramps()
		_place_ramps_core()
		if _count_large_passable_gaps() < current_gap_count:
			return true
	_forbidden_ramp_cells = original_forbidden
	_restore_ramps(snapshot)
	return false

func _snapshot_ramps() -> Array:
	var ramps: Array = []
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] != LevelTileDataScript.TileType.RAMP:
				continue
			ramps.append({
				"cell": Vector2i(x, y),
				"dir": _ramp_dir_map[x][y],
			})
	return ramps

func _restore_ramps(snapshot: Array) -> void:
	_clear_all_ramps()
	for ramp in snapshot:
		var cell: Vector2i = ramp["cell"]
		_place_ramp(cell, ramp["dir"])

func _clear_all_ramps() -> void:
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] == LevelTileDataScript.TileType.RAMP:
				_tile_type_map[x][y] = LevelTileDataScript.TileType.NORMAL
			_ramp_dir_map[x][y] = Vector2i.ZERO

func _prune_invalid_ramps() -> void:
	var changed: bool = true
	while changed:
		changed = false
		for x in range(map_width):
			for y in range(map_height):
				if _tile_type_map[x][y] != LevelTileDataScript.TileType.RAMP:
					continue
				var cell := Vector2i(x, y)
				var dir: Vector2i = _ramp_dir_map[x][y]
				if dir == Vector2i.ZERO or not _is_valid_ramp_candidate(cell, dir):
					_tile_type_map[x][y] = LevelTileDataScript.TileType.NORMAL
					_ramp_dir_map[x][y] = Vector2i.ZERO
					changed = true

func _is_isolated_peak(cell: Vector2i, h: int) -> bool:
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for dir in dirs:
		var nb: Vector2i = cell + dir
		if nb.x < 0 or nb.x >= map_width or nb.y < 0 or nb.y >= map_height:
			return false
		if _height_map[nb.x][nb.y] >= h:
			return false
	return true

func _is_valid_ramp_candidate(low_cell: Vector2i, uphill_dir: Vector2i) -> bool:
	var high_cell: Vector2i = low_cell + uphill_dir
	var low_entry: Vector2i = low_cell - uphill_dir
	var high_exit: Vector2i = high_cell + uphill_dir
	if not _is_valid_cell(low_cell) or not _is_valid_cell(low_entry) or not _is_valid_cell(high_cell) or not _is_valid_cell(high_exit):
		return false
	if _tile_type_map[low_cell.x][low_cell.y] == LevelTileDataScript.TileType.OBSTACLE:
		return false
	if _tile_type_map[low_entry.x][low_entry.y] == LevelTileDataScript.TileType.OBSTACLE:
		return false
	if _tile_type_map[high_cell.x][high_cell.y] == LevelTileDataScript.TileType.OBSTACLE:
		return false
	if _tile_type_map[high_exit.x][high_exit.y] == LevelTileDataScript.TileType.OBSTACLE:
		return false
	var low_h: int = _height_map[low_cell.x][low_cell.y]
	var high_h: int = _height_map[high_cell.x][high_cell.y]
	if _height_map[low_entry.x][low_entry.y] != low_h:
		return false
	if high_h != low_h + 1:
		return false
	if _height_map[high_exit.x][high_exit.y] != high_h:
		return false
	if _has_entry_to_entry_conflict(low_cell, uphill_dir):
		return false
	if _has_invalid_entry_side_ramp_neighbor(low_cell, uphill_dir):
		return false
	if _has_diagonal_highland_pinch(low_cell, uphill_dir):
		return false
	if not _can_traverse_sim(low_entry, low_cell, low_cell, uphill_dir):
		return false
	if not _can_traverse_sim(low_cell, high_cell, low_cell, uphill_dir):
		return false
	if not _can_traverse_sim(high_cell, high_exit, low_cell, uphill_dir):
		return false
	if not _has_path_sim(low_entry, high_cell, low_cell, uphill_dir):
		return false
	var low_blocked: Dictionary = {low_cell: true, high_cell: true}
	if not _has_alt_route_from(low_entry, low_blocked, low_cell, uphill_dir):
		return false
	var high_blocked: Dictionary = {low_cell: true, low_entry: true}
	if not _has_alt_route_from(high_cell, high_blocked, low_cell, uphill_dir):
		return false
	return true

## Avoid placing two ramps whose low-side entrances directly face each other.
func _has_entry_to_entry_conflict(low_cell: Vector2i, uphill_dir: Vector2i) -> bool:
	var my_entry: Vector2i = low_cell - uphill_dir
	if not _is_valid_cell(my_entry):
		return true
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] != LevelTileDataScript.TileType.RAMP:
				continue
			var other_dir: Vector2i = _ramp_dir_map[x][y]
			if other_dir == Vector2i.ZERO:
				continue
			var other_entry := Vector2i(x, y) - other_dir
			var delta: Vector2i = other_entry - my_entry
			if abs(delta.x) + abs(delta.y) != 1:
				continue
			if uphill_dir == delta and other_dir == Vector2i(-delta.x, -delta.y):
				return true
	return false

## Entry-side ramp restriction:
## around the ramp's low side (entry + two side-adjacent cells), touching another ramp
## is forbidden unless that neighbouring ramp's legal exit points to this low_cell.
func _has_invalid_entry_side_ramp_neighbor(low_cell: Vector2i, uphill_dir: Vector2i) -> bool:
	var entry: Vector2i = low_cell - uphill_dir
	var side_a: Vector2i
	var side_b: Vector2i
	if uphill_dir.x != 0:
		side_a = low_cell + Vector2i(0, 1)
		side_b = low_cell + Vector2i(0, -1)
	else:
		side_a = low_cell + Vector2i(1, 0)
		side_b = low_cell + Vector2i(-1, 0)

	for n in [entry, side_a, side_b]:
		if not _is_valid_cell(n):
			continue
		if _tile_type_map[n.x][n.y] != LevelTileDataScript.TileType.RAMP:
			continue
		if not _is_ramp_exit_to_cell(n, low_cell):
			return true

	# Extra rule: the low-side entry must not face another ramp's side face.
	# This catches cases where entry is adjacent to a ramp laterally, which creates
	# a visually/logic-invalid connection.
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nb: Vector2i = entry + dir
		if not _is_valid_cell(nb):
			continue
		if _tile_type_map[nb.x][nb.y] != LevelTileDataScript.TileType.RAMP:
			continue
		if _is_ramp_side_to_cell(nb, entry):
			return true
	return false

func _is_ramp_exit_to_cell(ramp_cell: Vector2i, target_cell: Vector2i) -> bool:
	var dir: Vector2i = _ramp_dir_map[ramp_cell.x][ramp_cell.y]
	if dir == Vector2i.ZERO:
		return false
	return ramp_cell + dir == target_cell

func _is_ramp_side_to_cell(ramp_cell: Vector2i, target_cell: Vector2i) -> bool:
	var dir: Vector2i = _ramp_dir_map[ramp_cell.x][ramp_cell.y]
	if dir == Vector2i.ZERO:
		return false
	if dir.x != 0:
		return target_cell == ramp_cell + Vector2i(0, 1) or target_cell == ramp_cell + Vector2i(0, -1)
	return target_cell == ramp_cell + Vector2i(1, 0) or target_cell == ramp_cell + Vector2i(-1, 0)

## Visual-quality guard:
## Reject ramps whose side-diagonal forms a high/low corner pinch.
## This is the common "ramp diagonal clips another highland corner" case.
func _has_diagonal_highland_pinch(low_cell: Vector2i, uphill_dir: Vector2i) -> bool:
	var high_cell: Vector2i = low_cell + uphill_dir
	if not _is_valid_cell(high_cell):
		return true
	var low_h: int = _height_map[low_cell.x][low_cell.y]
	var high_h: int = _height_map[high_cell.x][high_cell.y]

	var side_a: Vector2i
	var side_b: Vector2i
	if uphill_dir.x != 0:
		side_a = Vector2i(0, 1)
		side_b = Vector2i(0, -1)
	else:
		side_a = Vector2i(1, 0)
		side_b = Vector2i(-1, 0)

	for side in [side_a, side_b]:
		var low_side: Vector2i = low_cell + side
		var high_side: Vector2i = high_cell + side
		if not _is_valid_cell(low_side) or not _is_valid_cell(high_side):
			continue
		if _tile_type_map[low_side.x][low_side.y] == LevelTileDataScript.TileType.OBSTACLE:
			continue
		if _tile_type_map[high_side.x][high_side.y] == LevelTileDataScript.TileType.OBSTACLE:
			continue
		var low_side_h: int = _height_map[low_side.x][low_side.y]
		var high_side_h: int = _height_map[high_side.x][high_side.y]
		# Side band stays low, but the diagonal high-side corner is still high:
		# this produces the visually awkward corner pinch around ramps.
		if low_side_h <= low_h and high_side_h >= high_h:
			return true

	return false

## After ramp placement, guarantee that at least one enemy-zone cell is reachable
## from the player zone.  If not, punch the narrowest gap in the terrain barrier
## (flatten the cheapest border cell to reachable height) and re-place ramps.
## Repeats up to 4 times so multi-step cliffs are handled.
func _ensure_spawn_zone_connectivity() -> bool:
	var dirs = _dirs()

	for _attempt in range(4):
		# BFS flood from all player-zone passable cells.
		var reachable: Dictionary = {}
		var queue: Array = []
		for x in range(map_width):
			for y in range(map_height):
				var c := Vector2i(x, y)
				if _is_in_player_zone(c) and _is_passable_cell(c) and not reachable.has(c):
					reachable[c] = true
					queue.append(c)
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_front()
			for dir in dirs:
				var nb: Vector2i = cur + dir
				if not _is_valid_cell(nb) or reachable.has(nb) or not _is_passable_cell(nb):
					continue
				if not _can_traverse_sim(cur, nb):
					continue
				reachable[nb] = true
				queue.append(nb)

		# Check whether any enemy-zone cell is already reachable.
		var connected := false
		for x in range(map_width):
			for y in range(map_height):
				if _is_in_enemy_zone(Vector2i(x, y)) and reachable.has(Vector2i(x, y)):
					connected = true
					break
			if connected:
				break
		if connected:
			return true

		# Find the adjacent pair (reachable R, unreachable passable U) with the
		# smallest height difference — i.e., the cheapest terrain bridge.
		var best_r := Vector2i(-1, -1)
		var best_u := Vector2i(-1, -1)
		var best_diff: int = 9999
		for rcell: Vector2i in reachable.keys():
			for dir in dirs:
				var nb: Vector2i = rcell + dir
				if not _is_valid_cell(nb) or reachable.has(nb):
					continue
				if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
					continue
				var diff: int = abs(_height_map[rcell.x][rcell.y] - _height_map[nb.x][nb.y])
				if diff < best_diff:
					best_diff = diff
					best_r = rcell
					best_u = nb

		if best_r == Vector2i(-1, -1):
			push_warning("[RNG] _ensure_spawn_zone_connectivity: no passable border found.")
			return false

		# Flatten the unreachable border cell to the same height as the reachable
		# neighbour — this punches a notch in the cliff wall, enabling direct movement.
		var r_h: int = _height_map[best_r.x][best_r.y]
		_height_map[best_u.x][best_u.y] = r_h
		if _tile_type_map[best_u.x][best_u.y] == LevelTileDataScript.TileType.RAMP:
			_tile_type_map[best_u.x][best_u.y] = LevelTileDataScript.TileType.NORMAL
			_ramp_dir_map[best_u.x][best_u.y] = Vector2i.ZERO

		# Re-place ramps so the new notch is picked up as a ramp candidate.
		_clear_all_ramps()
		_place_ramps_core()
		_prune_invalid_ramps()
		_repair_large_passable_regions()
		_prune_invalid_ramps()
		_resolve_ramp_diagonal_pinches()

	push_warning("[RNG] _ensure_spawn_zone_connectivity: gave up after 4 attempts.")
	return false

## Post-placement cleanup: resolve remaining diagonal highland pinches.
## For an isolated corner (≤1 same-height neighbours) → flatten the diagonal
## cell to the ramp's low height.  For cells embedded in a large highland
## (≥2 same-height neighbours) → remove the ramp instead.
func _resolve_ramp_diagonal_pinches() -> void:
	const DIRS4 = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var terrain_changed := false
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] != LevelTileDataScript.TileType.RAMP:
				continue
			var cell := Vector2i(x, y)
			var dir: Vector2i = _ramp_dir_map[x][y]
			if dir == Vector2i.ZERO:
				continue
			var high_cell: Vector2i = cell + dir
			if not _is_valid_cell(high_cell):
				continue
			var low_h: int = _height_map[cell.x][cell.y]
			var high_h: int = _height_map[high_cell.x][high_cell.y]
			var side_a: Vector2i
			var side_b: Vector2i
			if dir.x != 0:
				side_a = Vector2i(0, 1)
				side_b = Vector2i(0, -1)
			else:
				side_a = Vector2i(1, 0)
				side_b = Vector2i(-1, 0)
			var ramp_removed := false
			for side in [side_a, side_b]:
				if ramp_removed:
					break
				var low_side: Vector2i = cell + side
				var high_side: Vector2i = high_cell + side
				if not _is_valid_cell(low_side) or not _is_valid_cell(high_side):
					continue
				if _tile_type_map[low_side.x][low_side.y] == LevelTileDataScript.TileType.OBSTACLE:
					continue
				if _tile_type_map[high_side.x][high_side.y] == LevelTileDataScript.TileType.OBSTACLE:
					continue
				var low_side_h: int = _height_map[low_side.x][low_side.y]
				var high_side_h: int = _height_map[high_side.x][high_side.y]
				if low_side_h <= low_h and high_side_h >= high_h:
					# Count same-height neighbours to decide resolution strategy.
					var same_h_count: int = 0
					for d in DIRS4:
						var nb: Vector2i = high_side + d
						if not _is_valid_cell(nb):
							continue
						if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
							continue
						if _height_map[nb.x][nb.y] >= high_h:
							same_h_count += 1
					if same_h_count <= 1:
						# Isolated corner — flatten to ramp base height.
						_height_map[high_side.x][high_side.y] = low_h
						if _tile_type_map[high_side.x][high_side.y] == LevelTileDataScript.TileType.RAMP:
							_tile_type_map[high_side.x][high_side.y] = LevelTileDataScript.TileType.NORMAL
							_ramp_dir_map[high_side.x][high_side.y] = Vector2i.ZERO
						terrain_changed = true
					else:
						# Part of a large highland — remove the ramp.
						_tile_type_map[cell.x][cell.y] = LevelTileDataScript.TileType.NORMAL
						_ramp_dir_map[cell.x][cell.y] = Vector2i.ZERO
						ramp_removed = true
	if terrain_changed:
		_prune_invalid_ramps()

func _place_ramp(cell: Vector2i, uphill_dir: Vector2i) -> void:
	_tile_type_map[cell.x][cell.y] = LevelTileDataScript.TileType.RAMP
	_ramp_dir_map[cell.x][cell.y] = uphill_dir

func _is_valid_cell(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= map_width or cell.y < 0 or cell.y >= map_height:
		return false
	if hex_mode:
		var mid_x: int = map_width / 2
		var mid_y: int = map_height / 2
		var q: int = cell.x - mid_x
		var r: int = cell.y - mid_y
		var hradius: int = maxi(map_width, map_height) / 2
		return abs(q) + abs(r) + abs(-q - r) <= hradius * 2
	return true

# ── Zone helpers (attack direction) ──────────────────────────────────────────

## Resolve attack_direction to _resolved_direction (always 0–7).
func _resolve_attack_direction() -> void:
	if attack_direction == ATTACK_DIR_RANDOM:
		_resolved_direction = _rng.randi_range(0, 7)
	else:
		_resolved_direction = attack_direction

## Returns a score in [0, 1]: 0 = player side, 1 = enemy side.
func _cell_zone_score(cell: Vector2i) -> float:
	var x: float = float(cell.x)
	var y: float = float(cell.y)
	var W: float = float(map_width  - 1)
	var H: float = float(map_height - 1)
	if W <= 0.0 or H <= 0.0:
		return 0.0
	match _resolved_direction:
		ATTACK_DIR_S_N:   return (H - y) / H
		ATTACK_DIR_N_S:   return y / H
		ATTACK_DIR_W_E:   return x / W
		ATTACK_DIR_E_W:   return (W - x) / W
		ATTACK_DIR_SW_NE: return (x + H - y) / (W + H)
		ATTACK_DIR_NE_SW: return (W - x + y) / (W + H)
		ATTACK_DIR_SE_NW: return (W - x + H - y) / (W + H)
		ATTACK_DIR_NW_SE: return (x + y) / (W + H)
	return 0.0

## Whether a cell is in the 35 % player-side zone.
func _is_in_player_zone(cell: Vector2i) -> bool:
	return _cell_zone_score(cell) <= 0.35

## Whether a cell is in the enemy zone.
## For RANDOM scatter mode the enemy zone is everywhere outside the player zone.
func _is_in_enemy_zone(cell: Vector2i) -> bool:
	if attack_direction == ATTACK_DIR_RANDOM:
		return not _is_in_player_zone(cell)
	return _cell_zone_score(cell) >= 0.65

func _is_ramp_cell_sim(cell: Vector2i, extra_ramp_cell: Vector2i = Vector2i(-1, -1)) -> bool:
	if cell == extra_ramp_cell:
		return true
	return _is_valid_cell(cell) and _tile_type_map[cell.x][cell.y] == LevelTileDataScript.TileType.RAMP

func _get_ramp_dir_sim(cell: Vector2i, extra_ramp_cell: Vector2i = Vector2i(-1, -1), extra_ramp_dir: Vector2i = Vector2i.ZERO) -> Vector2i:
	if cell == extra_ramp_cell:
		return extra_ramp_dir
	if not _is_valid_cell(cell):
		return Vector2i.ZERO
	return _ramp_dir_map[cell.x][cell.y]

func _ramp_allows_step_sim(ramp_cell: Vector2i, other_cell: Vector2i, extra_ramp_cell: Vector2i, extra_ramp_dir: Vector2i) -> bool:
	var dir: Vector2i = _get_ramp_dir_sim(ramp_cell, extra_ramp_cell, extra_ramp_dir)
	if dir == Vector2i.ZERO:
		return false
	return other_cell == ramp_cell + dir or other_cell == ramp_cell - dir

func _is_ramp_height_transition_sim(from_cell: Vector2i, to_cell: Vector2i, extra_ramp_cell: Vector2i, extra_ramp_dir: Vector2i) -> bool:
	if _is_ramp_cell_sim(from_cell, extra_ramp_cell):
		var dir: Vector2i = _get_ramp_dir_sim(from_cell, extra_ramp_cell, extra_ramp_dir)
		return to_cell == from_cell + dir or to_cell == from_cell - dir
	if _is_ramp_cell_sim(to_cell, extra_ramp_cell):
		var dir_to: Vector2i = _get_ramp_dir_sim(to_cell, extra_ramp_cell, extra_ramp_dir)
		return from_cell == to_cell + dir_to or from_cell == to_cell - dir_to
	return false

func _can_traverse_sim(from_cell: Vector2i, to_cell: Vector2i, extra_ramp_cell: Vector2i = Vector2i(-1, -1), extra_ramp_dir: Vector2i = Vector2i.ZERO) -> bool:
	var delta: Vector2i = to_cell - from_cell
	if not _adjacent(from_cell, to_cell):
		return false
	if not _is_valid_cell(to_cell):
		return false
	if _tile_type_map[to_cell.x][to_cell.y] == LevelTileDataScript.TileType.OBSTACLE:
		return false
	if not hex_mode:
		if _is_ramp_cell_sim(from_cell, extra_ramp_cell) and not _ramp_allows_step_sim(from_cell, to_cell, extra_ramp_cell, extra_ramp_dir):
			return false
		if _is_ramp_cell_sim(to_cell, extra_ramp_cell) and not _ramp_allows_step_sim(to_cell, from_cell, extra_ramp_cell, extra_ramp_dir):
			return false
	var from_h: int = _height_map[from_cell.x][from_cell.y]
	var to_h: int = _height_map[to_cell.x][to_cell.y]
	if from_h == to_h:
		return true
	if abs(from_h - to_h) != 1:
		return false
	if hex_mode:
		return true
	return _is_ramp_height_transition_sim(from_cell, to_cell, extra_ramp_cell, extra_ramp_dir)

func _has_path_sim(start: Vector2i, goal: Vector2i, extra_ramp_cell: Vector2i, extra_ramp_dir: Vector2i) -> bool:
	if start == goal:
		return true
	var visited: Dictionary = {start: true}
	var queue: Array = [start]
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dir in dirs:
			var nb: Vector2i = cur + dir
			if not _is_valid_cell(nb):
				continue
			if visited.has(nb):
				continue
			if not _can_traverse_sim(cur, nb, extra_ramp_cell, extra_ramp_dir):
				continue
			if nb == goal:
				return true
			visited[nb] = true
			queue.append(nb)
	return false

func _has_alt_route_from(start: Vector2i, blocked: Dictionary, extra_ramp_cell: Vector2i, extra_ramp_dir: Vector2i) -> bool:
	var visited: Dictionary = {start: true}
	var queue: Array = [start]
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dir in dirs:
			var nb: Vector2i = cur + dir
			if not _is_valid_cell(nb):
				continue
			if blocked.has(nb) or visited.has(nb):
				continue
			if not _can_traverse_sim(cur, nb, extra_ramp_cell, extra_ramp_dir):
				continue
			return true
	return false

# ── Surface assignment ────────────────────────────────────────────────────────

## cluster_strength = 0 → random per-cell scatter.
## cluster_strength > 0 → blob-growth; each blob keeps the same surface type.

func _assign_surfaces() -> void:
	var paintable: Array[String] = []
	for s in allowed_surfaces:
		if not s.is_empty() and s != "none":
			paintable.append(s)
	if paintable.is_empty() or surface_coverage <= 0.0:
		return

	var dirs = _dirs()

	# Collect all passable cells.
	var passable: Array = []
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] != LevelTileDataScript.TileType.OBSTACLE:
				passable.append(Vector2i(x, y))

	var target_count: int = int(passable.size() * surface_coverage)
	if target_count <= 0:
		return

	_shuffle(passable)

	if cluster_strength <= 0.0:
		# Pure random scatter: each cell picks any allowed surface independently.
		for i in range(mini(target_count, passable.size())):
			var c: Vector2i = passable[i]
			_surface_map[c.x][c.y] = paintable[_rng.randi_range(0, paintable.size() - 1)]
	else:
		# Blob growth: each seed propagates its surface type to neighbours.
		var seed_fraction: float = lerpf(0.5, 0.08, cluster_strength)
		var seed_count: int = maxi(1, int(target_count * seed_fraction))
		var placed: int = 0
		var grow_queue: Array = []  # elements: {"cell": Vector2i, "surf": String}

		for i in range(mini(seed_count, passable.size())):
			var c: Vector2i = passable[i]
			var surf: String = paintable[_rng.randi_range(0, paintable.size() - 1)]
			_surface_map[c.x][c.y] = surf
			grow_queue.append({"cell": c, "surf": surf})
			placed += 1

		var grow_prob: float = cluster_strength * 0.80
		while placed < target_count and not grow_queue.is_empty():
			var entry: Dictionary = grow_queue.pop_front()
			var cur: Vector2i = entry["cell"]
			var surf: String  = entry["surf"]
			for dir in dirs:
				if placed >= target_count:
					break
				var nb := Vector2i(cur.x + dir.x, cur.y + dir.y)
				if nb.x < 0 or nb.x >= map_width or nb.y < 0 or nb.y >= map_height:
					continue
				if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
					continue
				if _surface_map[nb.x][nb.y] != "none":
					continue
				if _rng.randf() < grow_prob:
					_surface_map[nb.x][nb.y] = surf
					grow_queue.append({"cell": nb, "surf": surf})
					placed += 1

# ── Write to LevelConfigData ──────────────────────────────────────────────────

func _write_tiles_to_config(config: LevelConfigData) -> void:
	for x in range(map_width):
		for y in range(map_height):
			var h: int        = _height_map[x][y] + base_height
			var tt: int       = _tile_type_map[x][y]
			var surf: String  = _surface_map[x][y]
			var terrain_variant: String = _terrain_variant_map[x][y]
			# Skip tiles that match the baseline defaults so the .tres stays lean.
			if h == base_height and tt == LevelTileDataScript.TileType.NORMAL and surf == "none" and terrain_variant == "plains":
				continue
			var tile := LevelTileDataScript.new()
			if hex_mode:
				tile.cell = Vector2i(x - map_width / 2, y - map_height / 2)
			else:
				tile.cell = Vector2i(x, y)
			tile.height          = h
			tile.tile_type       = tt
			tile.surface_id      = surf
			tile.terrain_variant = terrain_variant
			if hex_mode:
				tile.ramp_uphill_dir = Vector2i(1, 0)
			else:
				tile.ramp_uphill_dir = _get_ramp_dir(x, y) if tt == LevelTileDataScript.TileType.RAMP else Vector2i(1, 0)
			config.tiles.append(tile)

func _get_ramp_dir(x: int, y: int) -> Vector2i:
	var dir: Vector2i = _ramp_dir_map[x][y]
	if dir != Vector2i.ZERO:
		return dir
	return _find_ramp_dir(x, y)

## Return the first cardinal direction pointing toward a cell exactly 1 higher.
func _find_ramp_dir(x: int, y: int) -> Vector2i:
	var cell_h: int = _height_map[x][y]
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx: int = x + dir.x
		var ny: int = y + dir.y
		if nx < 0 or nx >= map_width or ny < 0 or ny >= map_height:
			continue
		if _height_map[nx][ny] == cell_h + 1:
			return dir
	return Vector2i(1, 0)

# ── Spawn placement ───────────────────────────────────────────────────────────

func _place_spawns(config: LevelConfigData) -> void:
	if player_unit_ids.is_empty() and enemy_unit_ids.is_empty():
		return

	# Elevated plateaus in the player zone are eligible when they are large enough
	# to fit all player units (minimum 3 cells or need_player, whichever is larger).
	var need_player: int = player_unit_ids.size()
	var min_plateau: int  = maxi(3, need_player)
	var elevated_player_cells: Dictionary = _get_elevated_player_spawn_cells(min_plateau)
	var comps: Array = _build_spawn_components(elevated_player_cells)
	if comps.is_empty():
		push_warning("[RNG] No walkable component found for spawn placement.")
		return

	var need_enemy: int = enemy_unit_ids.size()
	var selected_idx: int = -1
	var best_size: int = -1

	for i in range(comps.size()):
		var c: Dictionary = comps[i]
		var pcount: int = c["player"].size()
		var ecount: int = c["enemy"].size()
		if pcount >= need_player and ecount >= need_enemy and c["size"] > best_size:
			selected_idx = i
			best_size = c["size"]

	if selected_idx < 0:
		for i in range(comps.size()):
			if comps[i]["size"] > best_size:
				selected_idx = i
				best_size = comps[i]["size"]
		push_warning("[RNG] No single connected region can host all units; placing the maximum possible in one region.")

	var selected: Dictionary = comps[selected_idx]
	var player_cands: Array = selected["player"]
	var enemy_cands: Array = selected["enemy"]
	_shuffle(player_cands)
	_shuffle(enemy_cands)

	# Final strict 4-directional reachability guard:
	# Keep only enemy cells genuinely reachable from the player zone via orthogonal movement + ramps.
	if not player_cands.is_empty():
		enemy_cands = _filter_reachable(player_cands, enemy_cands)
	if enemy_cands.is_empty():
		push_warning("[RNG] No enemy spawn positions reachable from player zone after strict 4-dir check.")

	# Player placement with distance constraint for 4 players.
	# If need_player == 4, select positions where all pairs are within distance 3 (Chebyshev).
	if need_player == 4 and player_cands.size() >= 4:
		var selected_players: Array = _select_clustered_spawn_positions(player_cands, 4, 3)
		if selected_players.size() == 4:
			player_cands = selected_players
	
	for i in range(mini(need_player, player_cands.size())):
		var s := LevelSpawnDataScript.new()
		s.unit_id = player_unit_ids[i]
		var cell: Vector2i = player_cands[i]
		if hex_mode:
			cell = Vector2i(cell.x - map_width / 2, cell.y - map_height / 2)
		s.cell    = cell
		config.player_spawns.append(s)

	for i in range(mini(need_enemy, enemy_cands.size())):
		var s := LevelSpawnDataScript.new()
		s.unit_id = enemy_unit_ids[i]
		var cell: Vector2i = enemy_cands[i]
		if hex_mode:
			cell = Vector2i(cell.x - map_width / 2, cell.y - map_height / 2)
		s.cell    = cell
		config.enemy_spawns.append(s)


## Keep only cells from `candidates` that are reachable from any cell in `sources`
## using strict 4-directional orthogonal movement respecting ramp and height rules.
func _filter_reachable(sources: Array, candidates: Array) -> Array:
	if sources.is_empty() or candidates.is_empty():
		return candidates
	var dirs = _dirs()
	var visited: Dictionary = {}
	var queue: Array = []
	for src: Vector2i in sources:
		if not visited.has(src):
			visited[src] = true
			queue.append(src)
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for dir in dirs:
			var nb: Vector2i = cur + dir
			if not _is_valid_cell(nb):
				continue
			if visited.has(nb):
				continue
			if not _can_traverse_sim(cur, nb):
				continue
			visited[nb] = true
			queue.append(nb)
	var result: Array = []
	for cand: Vector2i in candidates:
		if visited.has(cand):
			result.append(cand)
	return result

## Select N positions from candidates where all pairwise distances (Chebyshev) <= max_distance.
## Uses greedy algorithm: pick first candidate, then keep adding positions within distance.
func _select_clustered_spawn_positions(candidates: Array, count: int, max_distance: int) -> Array:
	if candidates.size() < count:
		return candidates.duplicate()
	
	var selected: Array = []
	var remaining: Array = candidates.duplicate()
	
	# Start with a random candidate
	if remaining.is_empty():
		return selected
	var first_idx = _rng.randi() % remaining.size()
	selected.append(remaining[first_idx])
	remaining.remove_at(first_idx)
	
	# Greedily add candidates that are within max_distance of all already-selected positions
	while selected.size() < count and not remaining.is_empty():
		var found = false
		for i in range(remaining.size()):
			var candidate: Vector2i = remaining[i]
			var valid = true
			for sel: Vector2i in selected:
				var dist = _hex_manhattan(abs(candidate.x - sel.x), abs(candidate.y - sel.y)) if hex_mode else maxi(absi(candidate.x - sel.x), absi(candidate.y - sel.y))
				if dist > max_distance:
					valid = false
					break
			if valid:
				selected.append(candidate)
				remaining.remove_at(i)
				found = true
				break
		
		# If no valid candidate found, fail gracefully
		if not found:
			break
	
	# If we couldn't find enough clustered positions, return what we got
	return selected

## Returns a Dictionary (used as a set) of cells inside the player zone that sit on
## an elevated (height > 0) NORMAL-tile plateau whose connected size is >= min_size.
## These cells are eligible as player spawn positions in addition to flat height-0 tiles.
func _get_elevated_player_spawn_cells(min_size: int) -> Dictionary:
	var eligible: Dictionary = {}
	var visited: Dictionary = {}
	var dirs = _dirs()

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			if visited.has(cell):
				continue
			if not _is_in_player_zone(cell):
				visited[cell] = true
				continue
			var h: int = _height_map[x][y]
			if h == 0 or _tile_type_map[x][y] != LevelTileDataScript.TileType.NORMAL:
				visited[cell] = true
				continue

			# BFS: find all connected same-height NORMAL cells within the player zone.
			var island: Array = []
			var queue: Array = [cell]
			visited[cell] = true
			while not queue.is_empty():
				var cur: Vector2i = queue.pop_front()
				island.append(cur)
				for dir in dirs:
					var nb: Vector2i = cur + dir
					if nb.x < 0 or nb.x >= map_width or nb.y < 0 or nb.y >= map_height:
						continue
					if visited.has(nb):
						continue
					if not _is_in_player_zone(nb):
						continue
					if _height_map[nb.x][nb.y] != h:
						continue
					if _tile_type_map[nb.x][nb.y] != LevelTileDataScript.TileType.NORMAL:
						continue
					visited[nb] = true
					queue.append(nb)

			if island.size() >= min_size:
				for c in island:
					eligible[c] = true

	return eligible

func _build_spawn_components(elevated_player_cells: Dictionary = {}) -> Array:
	var comps: Array = []
	var visited: Dictionary = {}
	var dirs = _dirs()

	for x in range(map_width):
		for y in range(map_height):
			var start := Vector2i(x, y)
			if visited.has(start):
				continue
			if _tile_type_map[x][y] == LevelTileDataScript.TileType.OBSTACLE:
				continue

			var queue: Array = [start]
			visited[start] = true
			var cells: Array = []
			var player_cands: Array = []
			var enemy_cands: Array = []

			while not queue.is_empty():
				var cur: Vector2i = queue.pop_front()
				cells.append(cur)

				if _is_in_player_zone(cur) and _tile_type_map[cur.x][cur.y] == LevelTileDataScript.TileType.NORMAL:
					if _height_map[cur.x][cur.y] == 0 or elevated_player_cells.has(cur):
						player_cands.append(cur)
				if _is_in_enemy_zone(cur) and _tile_type_map[cur.x][cur.y] == LevelTileDataScript.TileType.NORMAL:
					enemy_cands.append(cur)

				for dir in dirs:
					var nb: Vector2i = cur + dir
					if not _is_valid_cell(nb):
						continue
					if visited.has(nb):
						continue
					if _tile_type_map[nb.x][nb.y] == LevelTileDataScript.TileType.OBSTACLE:
						continue
					if not _can_traverse_sim(cur, nb):
						continue
					visited[nb] = true
					queue.append(nb)

			comps.append({
				"size": cells.size(),
				"player": player_cands,
				"enemy": enemy_cands,
			})

	return comps

# ── Utilities ─────────────────────────────────────────────────────────────────

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp    = arr[i]
		arr[i]     = arr[j]
		arr[j]     = tmp

# ── Config partial-update helpers ─────────────────────────────────────────────

## Populate internal maps from an existing LevelConfigData.
func _load_maps_from_config(config: LevelConfigData) -> void:
	_init_maps()
	for tile in config.tiles:
		if tile == null:
			continue
		var x := tile.cell.x
		var y := tile.cell.y
		if x < 0 or x >= map_width or y < 0 or y >= map_height:
			continue
		_height_map[x][y]    = tile.height
		_tile_type_map[x][y] = tile.tile_type
		_surface_map[x][y]   = tile.surface_id
		_terrain_variant_map[x][y] = tile.terrain_variant if not tile.terrain_variant.is_empty() else "plains"
		if tile.tile_type == LevelTileDataScript.TileType.RAMP:
			_ramp_dir_map[x][y] = tile.ramp_uphill_dir

## Reset surface_id on all existing tiles, then paint from _surface_map.
## Creates minimal new tile entries only when a cell has no existing override.
func _merge_surfaces_to_config(config: LevelConfigData) -> void:
	for t in config.tiles:
		if t != null:
			t.surface_id = "none"
	for x in range(map_width):
		for y in range(map_height):
			var surf: String = _surface_map[x][y]
			if surf == "none":
				continue
			var cell := Vector2i(x, y)
			var found := false
			for t in config.tiles:
				if t != null and t.cell == cell:
					t.surface_id = surf
					t.terrain_variant = _terrain_variant_map[x][y]
					found = true
					break
			if not found:
				var tile := LevelTileDataScript.new()
				tile.cell       = cell
				tile.height     = _height_map[x][y]
				tile.tile_type  = _tile_type_map[x][y]
				tile.surface_id = surf
				tile.terrain_variant = _terrain_variant_map[x][y]
				config.tiles.append(tile)

## Remove old ramp tiles from config, then write new ramps from _tile_type_map.
func _merge_ramps_to_config(config: LevelConfigData) -> void:
	for i in range(config.tiles.size() - 1, -1, -1):
		var t = config.tiles[i]
		if t != null and t.tile_type == LevelTileDataScript.TileType.RAMP:
			config.tiles.remove_at(i)
	for x in range(map_width):
		for y in range(map_height):
			if _tile_type_map[x][y] != LevelTileDataScript.TileType.RAMP:
				continue
			var cell := Vector2i(x, y)
			var found := false
			for t in config.tiles:
				if t != null and t.cell == cell:
					t.tile_type       = LevelTileDataScript.TileType.RAMP
					t.terrain_variant = _terrain_variant_map[x][y]
					t.ramp_uphill_dir = _get_ramp_dir(x, y)
					found = true
					break
			if not found:
				var tile := LevelTileDataScript.new()
				tile.cell            = cell
				tile.height          = _height_map[x][y]
				tile.tile_type       = LevelTileDataScript.TileType.RAMP
				tile.surface_id      = _surface_map[x][y]
				tile.terrain_variant = _terrain_variant_map[x][y]
				tile.ramp_uphill_dir = _get_ramp_dir(x, y)
				config.tiles.append(tile)
