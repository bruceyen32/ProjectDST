## VolcanicEruptionModule.gd -- Shaman volcanic eruption.
##
## Resolves a deterministic targeted impact first, then scatters fire-rain
## surfaces across the whole map. Random landing cells never deal immediate
## damage; any later damage is handled by the shared surface rules.

class_name VolcanicEruptionModule
extends SkillEffectModule

const CombatResolver = preload("res://scripts/battle/CombatResolver.gd")
const SurfaceSystem = preload("res://scripts/battle/SurfaceSystem.gd")

const RANDOM_SEED := -1

@export_group("Impact")
## Uses the cells produced by the skill's normal AREA targeting and preview.
## Disable this to let this module's impact_radius define the blast instead.
@export var use_targeting_cells: bool = true
@export_range(0, 8) var impact_radius: int = 2
@export var use_skill_damage_values: bool = true
@export var impact_base_damage: int = 30
@export var impact_damage_multiplier: float = 0.8
@export var impact_damage_color: Color = Color(1.0, 0.42, 0.14, 1.0)

@export_group("Fire Rain")
@export_range(0, 32) var fire_rain_count: int = 6
@export_range(1, 12) var fire_duration_rounds: int = 3
## A distance of 2 means selected landing cells are not adjacent.
@export_range(1, 8) var minimum_fire_distance: int = 2
## -1 allows the whole map.  A non-negative value keeps the additional fire
## rain outside that radius around the selected impact point.
@export_range(-1, 8) var target_exclusion_radius: int = -1
## If the map is too small, progressively relax separation until the requested
## count can be filled. The selection always prefers the configured distance.
@export var relax_distance_when_needed: bool = true
## -1 randomizes each cast. Any value >= 0 makes landing cells reproducible.
@export var rng_seed: int = RANDOM_SEED


func can_execute(context: SkillExecutionContext) -> bool:
	return enabled \
		and context.manager != null \
		and context.skill != null \
		and context.is_caster_valid() \
		and context.caster.data != null


func execute(context: SkillExecutionContext) -> bool:
	if not can_execute(context):
		return false
	var grid = context.get_grid()
	if grid == null or not grid.is_valid_cell(context.target_cell):
		return false

	var impact_cells: Array = _get_impact_cells(context, grid)
	await _apply_impact_damage(context, grid, impact_cells)

	var fire_cells: Array = select_fire_rain_cells(grid, context.target_cell)
	_apply_fire_rain(context, grid, fire_cells)

	var event_cells: Array = impact_cells.duplicate()
	for fire_cell in fire_cells:
		if not event_cells.has(fire_cell):
			event_cells.append(fire_cell)
	context.runtime_context["volcanic_impact_cells"] = impact_cells.duplicate()
	context.runtime_context["volcanic_fire_rain_cells"] = fire_cells.duplicate()
	context.emit_skill_used(event_cells)
	return false


## Public so deterministic tests can inspect landing cells without executing
## damage. Set seed_override >= 0 to inject a one-off seed for the query.
func select_fire_rain_cells(grid, target_cell: Vector2i, seed_override: int = RANDOM_SEED) -> Array:
	if grid == null or fire_rain_count <= 0:
		return []

	var candidates: Array = _get_fire_rain_candidates(grid, target_cell)
	if candidates.is_empty():
		return []

	# get_all_cells() is deterministic today, but sorting here keeps seeded
	# results stable even if a grid implementation changes its storage order.
	candidates.sort_custom(func(a, b):
		var cell_a: Vector2i = a
		var cell_b: Vector2i = b
		return cell_a.x < cell_b.x or (cell_a.x == cell_b.x and cell_a.y < cell_b.y)
	)
	var rng := RandomNumberGenerator.new()
	var effective_seed: int = seed_override if seed_override >= 0 else rng_seed
	if effective_seed >= 0:
		rng.seed = effective_seed
	else:
		rng.randomize()
	_shuffle_with_rng(candidates, rng)

	var selected: Array = []
	var separation := maxi(1, minimum_fire_distance)
	while separation >= 1 and selected.size() < fire_rain_count:
		_append_candidates_at_distance(grid, candidates, selected, separation)
		if not relax_distance_when_needed:
			break
		separation -= 1
	return selected


func _get_impact_cells(context: SkillExecutionContext, grid) -> Array:
	if use_targeting_cells and not context.affected_cells.is_empty():
		return context.affected_cells.filter(func(cell):
			return grid.is_valid_cell(cell)
		)
	if "map_radius" in grid:
		return grid.get_cells_in_range(context.target_cell, impact_radius, 0)
	return grid.get_cells_in_range_8(context.target_cell, impact_radius, 0)


func _apply_impact_damage(context: SkillExecutionContext, grid, impact_cells: Array) -> void:
	var values := _resolve_damage_values(context)
	var caster_attack: int = context.caster.data.get_effective_attack()
	var damage := maxi(1, int(round(float(values["base"]) + float(caster_attack) * float(values["multiplier"]))))
	for cell_variant in impact_cells:
		var cell: Vector2i = cell_variant
		var target = grid.get_unit_on_cell(cell)
		if target == null or not is_instance_valid(target) or not target.is_alive:
			continue
		if target.data == null or target.data.team == context.caster.data.team:
			continue
		await CombatResolver.apply_combat_damage(
			context.manager,
			context.caster,
			target,
			damage,
			false,
			impact_damage_color,
			context.skill
		)


func _resolve_damage_values(context: SkillExecutionContext) -> Dictionary:
	if use_skill_damage_values and context.skill != null:
		return {
			"base": int(context.skill.base_damage),
			"multiplier": float(context.skill.damage_multiplier),
		}
	return {
		"base": impact_base_damage,
		"multiplier": impact_damage_multiplier,
	}


func _get_fire_rain_candidates(grid, target_cell: Vector2i) -> Array:
	var candidates: Array = []
	for cell_variant in grid.get_all_cells():
		var cell: Vector2i = cell_variant
		if not grid.is_valid_cell(cell) or grid.is_obstacle_cell(cell):
			continue
		if target_exclusion_radius >= 0 and _cell_distance(grid, cell, target_cell) <= target_exclusion_radius:
			continue
		# Chasms reject surfaces and deep water is not a walkable burning tile;
		# exclude both rather than reporting a fire-rain landing that has no
		# meaningful battlefield presence.
		if grid.has_method("get_cell_terrain_variant"):
			var terrain_variant := String(grid.get_cell_terrain_variant(cell))
			if terrain_variant in ["chasm", "deep_water"]:
				continue
		candidates.append(cell)
	return candidates


func _append_candidates_at_distance(grid, candidates: Array, selected: Array, separation: int) -> void:
	for cell_variant in candidates:
		if selected.size() >= fire_rain_count:
			return
		var cell: Vector2i = cell_variant
		if selected.has(cell):
			continue
		var has_room := true
		for chosen_variant in selected:
			var chosen: Vector2i = chosen_variant
			if _cell_distance(grid, cell, chosen) < separation:
				has_room = false
				break
		if has_room:
			selected.append(cell)


func _apply_fire_rain(context: SkillExecutionContext, grid, fire_cells: Array) -> void:
	if fire_cells.is_empty():
		return
	# Fire rain follows the same surface rules as every other fire skill. In
	# particular, striking any oil cell ignites that full connected oil pool.
	var original_surfaces: Dictionary = {}
	for cell_variant in fire_cells:
		var cell: Vector2i = cell_variant
		original_surfaces[cell] = grid.get_cell_surface_id(cell)

	# Volcanic Eruption uses physical damage for its impact, but its rain is a
	# fire-surface application. Provide the shared resolver a fire-typed copy so
	# it can retain the global oil, water, electrified-water and ice rules.
	var fire_surface_skill := context.skill.duplicate()
	fire_surface_skill.damage_type = SkillData.DamageType.FIRE
	var result: Dictionary = SurfaceSystem.process_fire_skill_surfaces(
		context.manager,
		fire_surface_skill,
		fire_cells,
		context.caster
	)
	context.runtime_context["volcanic_ignited_oil_cells"] = result.get("ignited_oil_cells", [])
	for cell_variant in fire_cells:
		var cell: Vector2i = cell_variant
		var original_surface := String(original_surfaces.get(cell, "none"))
		# Reactions are atomic. The shared resolver has already transformed these
		# cells; do not immediately overwrite them with fire.
		if original_surface in ["oil", "water", "electrified_water", "ice"]:
			continue
		grid.set_cell_surface(cell, "fire", false, fire_duration_rounds)
	grid.draw_base_map()


func _shuffle_with_rng(values: Array, rng: RandomNumberGenerator) -> void:
	for index in range(values.size() - 1, 0, -1):
		var other_index := rng.randi_range(0, index)
		var temporary = values[index]
		values[index] = values[other_index]
		values[other_index] = temporary


func _cell_distance(grid, a: Vector2i, b: Vector2i) -> int:
	if "map_radius" in grid:
		return int(grid.hex_distance(a, b))
	return maxi(abs(a.x - b.x), abs(a.y - b.y))
