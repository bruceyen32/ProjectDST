## RogueDashModule.gd — 影遁與霧行共用的可選格衝刺。
##
## 先用 grid.find_path 驗證路徑，再透過 BattleManager 的共用逐格移動入口
## 執行，確保陷阱、地表與進場反應仍照既有規則結算。技能移動本身免費，
## 因此只暫借恰好足夠的 movement_buffer，完成後收回未用配額。

class_name RogueDashModule
extends SkillEffectModule

const RogueState = preload("res://scripts/battle/skills/modules/RogueSkillState.gd")
const BattlePassiveSystem = preload("res://scripts/battle/BattlePassiveSystem.gd")

enum Mode {
	SHADOW_FEINT,
	MIST_STEP,
}

@export var mode: Mode = Mode.SHADOW_FEINT
@export var normal_range: int = 2
@export var steam_range: int = 4
@export var allow_deep_water: bool = false
@export var allow_chasm: bool = false

func blocks_when_rooted(_context: SkillExecutionContext) -> bool:
	return true

func can_execute(context: SkillExecutionContext) -> bool:
	return enabled and context.is_caster_valid() and _is_valid_destination(context, context.target_cell)

func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	return cells.filter(func(cell): return _is_valid_destination(context, cell))

func execute(context: SkillExecutionContext) -> bool:
	if not can_execute(context):
		return true
	var caster = context.caster
	var origin: Vector2i = caster.grid_pos
	var began_stealthed := RogueState.is_stealthed(context.manager, caster)
	var steam_empowered := RogueState.is_steam_cell(context.manager, origin) \
		or RogueState.is_steam_cell(context.manager, context.target_cell)
	var path: Array = context.get_grid().find_path(origin, context.target_cell, caster, true)
	if path.is_empty():
		return true

	var original_buffer := int(caster.movement_buffer)
	var gifted_buffer := _path_buffer_cost(context.get_grid(), origin, path)
	caster.movement_buffer += gifted_buffer
	await context.manager._move_unit_with_surface_checks(caster, path)
	if caster != null and is_instance_valid(caster):
		# 中途被地表或反應打斷時也不能留下技能暫借的移動配額。
		caster.movement_buffer = mini(int(caster.movement_buffer), original_buffer)

	if caster == null or not is_instance_valid(caster) or not caster.is_alive:
		return true
	var steam_screen_active: bool = steam_empowered \
		and context.manager._count_team_passive(context.manager.PASSIVE_STEAM_SCREEN) > 0
	if mode == Mode.SHADOW_FEINT:
		RogueState.apply_stealth(context.manager, caster, steam_empowered or steam_screen_active)
	elif began_stealthed:
		if steam_empowered:
			RogueState.apply_stealth(context.manager, caster, steam_screen_active)
		else:
			RogueState.remove_stealth(context.manager, caster)
	BattlePassiveSystem.grant_dash_ambush(context.manager, caster)

	context.emit_skill_used([caster.grid_pos])
	return true

func _is_valid_destination(context: SkillExecutionContext, cell: Vector2i) -> bool:
	if context.manager == null or not context.is_caster_valid():
		return false
	var grid = context.get_grid()
	if grid == null or cell == context.caster.grid_pos or not grid.is_valid_cell(cell):
		return false
	if grid.is_obstacle_cell(cell) or grid.get_unit_on_cell(cell) != null:
		return false
	var terrain := String(grid.get_cell_terrain_variant(cell))
	if terrain == "chasm" and not allow_chasm:
		return false
	if terrain == "deep_water" and not allow_deep_water:
		return false

	var steam_empowered := mode == Mode.MIST_STEP \
		and (RogueState.is_steam_cell(context.manager, context.caster.grid_pos) \
		or RogueState.is_steam_cell(context.manager, cell))
	# normal_range 是資源的基準規格；核心改造與其他 runtime modifier
	# 寫在 SkillData.range。若只讀固定 normal_range，預覽會顯示升級
	# 的紫色格圈，但實際衝刺仍會被基礎 2 格擋下。
	var runtime_normal_range := BattlePassiveSystem.get_effective_skill_range(context.manager, context.skill, context.caster)
	var range_delta := runtime_normal_range - normal_range
	var allowed := (steam_range + range_delta) if steam_empowered else runtime_normal_range
	allowed = maxi(0, allowed)
	if _distance(grid, context.caster.grid_pos, cell) > maxi(0, allowed):
		return false
	var path: Array = grid.find_path(context.caster.grid_pos, cell, context.caster, true)
	return not path.is_empty() and path.size() <= maxi(0, allowed)

func _distance(grid, origin: Vector2i, target: Vector2i) -> int:
	return grid.hex_distance(origin, target) if "map_radius" in grid \
		else maxi(abs(origin.x - target.x), abs(origin.y - target.y))

func _path_buffer_cost(grid, origin: Vector2i, path: Array) -> int:
	var total := 0
	var previous := origin
	for cell_variant in path:
		var cell: Vector2i = cell_variant
		total += maxi(0, int(grid.get_step_buffer_cost(previous, cell)))
		previous = cell
	return total
