extends SceneTree

const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const HexGridScript = preload("res://scripts/battle/HexGrid.gd")

class TestHexGrid:
	extends HexGridScript

	func draw_base_map() -> void:
		pass

class MockManager:
	extends RefCounted
	var hex_grid
	var iso_grid = null

func _init() -> void:
	var worldwind = SkillDataCsvLoader.load_skill("shaman_worldwind")
	var volcano = SkillDataCsvLoader.load_skill("shaman_volcanic_eruption")
	var earthquake = SkillDataCsvLoader.load_skill("shaman_earthquake")

	for skill in [worldwind, volcano, earthquake]:
		assert(skill != null, "Missing Shaman natural-disaster skill resource")
		assert(skill.implementation_status == SkillData.ImplementationStatus.COMPLETE)
		assert(not skill.effects.is_empty())

	assert(worldwind.effects[0] is GlobalDirectionalWindModule)
	assert(worldwind.ap_cost == 4 and worldwind.cooldown_turns == 4)
	assert(worldwind.effects[0].force == 1)

	assert(volcano.effects[0] is VolcanicEruptionModule)
	assert(volcano.area_radius == 2 and volcano.range == 5)
	assert(volcano.effects[0].fire_rain_count == 6)
	assert(volcano.effects[0].fire_duration_rounds == 3)
	assert(volcano.effects[0].minimum_fire_distance == 2)

	var grid = TestHexGrid.new()
	grid.map_radius = 5
	var first_fire_rain: Array = volcano.effects[0].select_fire_rain_cells(grid, Vector2i.ZERO, 20260820)
	var second_fire_rain: Array = volcano.effects[0].select_fire_rain_cells(grid, Vector2i.ZERO, 20260820)
	assert(first_fire_rain == second_fire_rain, "Seeded volcanic fire rain must be reproducible")
	assert(first_fire_rain.size() == 6, "Volcanic fire rain count mismatch")
	for index in range(first_fire_rain.size()):
		for other_index in range(index + 1, first_fire_rain.size()):
			assert(grid.hex_distance(first_fire_rain[index], first_fire_rain[other_index]) >= 2)
	var manager := MockManager.new()
	manager.hex_grid = grid
	var volcano_context := SkillExecutionContext.new()
	volcano_context.manager = manager
	volcano_context.skill = volcano
	var oil_origin := Vector2i.ZERO
	var connected_oil := oil_origin + HexGridScript.DIRS[0]
	grid.set_cell_surface(oil_origin, "oil")
	grid.set_cell_surface(connected_oil, "oil")
	volcano.effects[0]._apply_fire_rain(volcano_context, grid, [oil_origin])
	assert(grid.get_cell_surface_id(oil_origin) == "fire")
	assert(grid.get_cell_surface_id(connected_oil) == "fire", "Volcanic fire rain must ignite connected oil")

	assert(earthquake.effects.size() == 2)
	assert(earthquake.effects[0] is DamageModule)
	assert(earthquake.effects[1] is StatusEffectModule)
	assert(earthquake.effects[1].status_id == "off_balance")
	assert(earthquake.effects[1].target_selector == StatusEffectModule.TargetSelector.ALL_ENEMIES)

	var context := SkillExecutionContext.new()
	context.manager = manager
	context.skill = worldwind
	var compass_cells: Array = worldwind.effects[0].filter_targetable_cells(context, [])
	assert(compass_cells.size() == 6, "Worldwind must expose all six map-centered directions")
	for direction in HexGridScript.DIRS:
		assert(direction in compass_cells)

	grid.free()
	print("Shaman natural skill validation passed.")
	quit()
