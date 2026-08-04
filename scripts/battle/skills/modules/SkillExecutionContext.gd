## SkillExecutionContext.gd — 技能執行上下文
## 封裝所有模組執行所需的執行期資料，避免模組直接耦合 BattleManager 內部變數。
##
## 模組僅透過此 context 讀取 / 操作，不持有對 BattleManager 的直接引用。

class_name SkillExecutionContext
extends RefCounted

# ── 執行對象 ──────────────────────────────────────────────────
var manager                                # BattleManager（非型別化以避免循環引用）
var caster                                 # BattleUnit — 施放者
var skill: SkillData                       # 技能資源（含模組鏈）
var target_cell: Vector2i                  # 主要目標格
var affected_cells: Array = []             # 技能覆蓋的所有受影響格
var phase1_cell: Vector2i = Vector2i(-1, -1)  # 兩階段技能第一階段選擇格

# ── 執行期可變狀態 ──────────────────────────────────────────
## 模組間共用的任意鍵值空間（例如 ignited_oil_cells、holy_surface_owner_by_cell 等）
var runtime_context: Dictionary = {}

# ── 輔助存取 ──────────────────────────────────────────────────
func get_grid():
	if manager == null:
		return null
	return manager.hex_grid if "hex_grid" in manager and manager.hex_grid != null else manager.iso_grid

func get_target():
	var grid = get_grid()
	if grid == null:
		return null
	return grid.get_unit_on_cell(target_cell)

func get_caster_cell() -> Vector2i:
	if caster == null or not is_instance_valid(caster):
		return Vector2i(-1, -1)
	return caster.grid_pos

func is_caster_valid() -> bool:
	return caster != null and is_instance_valid(caster) and caster.is_alive

func is_target_valid() -> bool:
	var target = get_target()
	return target != null and is_instance_valid(target) and target.is_alive

func get_tree():
	if manager == null:
		return null
	return manager.get_tree()

func emit_skill_used(cells: Array = []) -> void:
	if manager == null:
		return
	var cells_to_emit: Array = cells if not cells.is_empty() else [target_cell]
	manager.EventBus.unit_used_skill.emit(caster, skill.skill_name_key, cells_to_emit)

func build_from_base(executor_context: Dictionary) -> void:
	## 從 SkillRuntimeBuilder 傳入的基底資料填充
	manager = executor_context.get("manager", null)
	caster = executor_context.get("caster", null)
	skill = executor_context.get("skill", null) as SkillData
	target_cell = executor_context.get("target_cell", Vector2i(-1, -1))
	affected_cells = (executor_context.get("affected_cells", []) as Array).duplicate()
	runtime_context = executor_context.get("runtime_context", {}).duplicate()
