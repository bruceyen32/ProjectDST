# 實裝代碼修改清單

## 需要修改的檔案與程式碼範例

### 1. UnitData.gd - 新增敵人設計層屬性

**檔案**：`scripts/units/UnitData.gd`

**修改內容**：在現有屬性之後新增 4 個敵人設計層屬性

**程式碼範例**：
```gdscript
class_name UnitData
extends Resource

var unit_name_key: String = ""
var unit_name: String = ""
var team: int = 0  # 0 = player, 1 = enemy
var max_hp: int = 100
var attack: int = 20
# ... 其他既有屬性 ...

# 新增敵人設計層資訊（以下為新增內容）
var enemy_family: String = ""           # 壓迫型|防禦型|召喚型 etc
var core_question_rel: String = ""       # REL-001|REL-002 etc
var level_band: String = ""             # early|mid|late
var ai_behavior_tag: String = ""        # 行為邏輯標籤用以查詢腳本
```

**影響範圍**：無破壞；新增屬性加上預設值

---

### 2. UnitDataCsvLoader.gd - 擴展 CSV 解析

**檔案**：`scripts/units/UnitDataCsvLoader.gd`

**修改內容**：在 `load_units()` 方法中新增欄位解析

**程式碼範例**：
```gdscript
static func load_units(csv_path: String) -> Dictionary:
	# ... 既有初始化 ...
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty():
			continue
		
		var id := _value_by_name(header, row, "id")
		if id == "" or id.begins_with("#"):
			continue

		var d := UnitData.new()
		d.unit_name_key = _value_by_name(header, row, "unit_name_key")
		d.unit_name = _value_by_name(header, row, "fallback_unit_name")
		# ... 既有解析 ...
		
		# 新增敵人設計層欄位解析（以下為新增內容）
		d.enemy_family = _value_by_name(header, row, "enemy_family")
		d.core_question_rel = _value_by_name(header, row, "core_question_rel")
		d.level_band = _value_by_name(header, row, "level_band")
		d.ai_behavior_tag = _value_by_name(header, row, "ai_behavior_tag")
		
		result[id] = d
	return result
```

**參照模式**：使用既有的 `_value_by_name(header, row, "column_name")` 模式
**錯誤處理**：若欄位不存在會返回空字串（符合既有行為）

---

### 3. BaseEnemyAI.gd - 建立敵人 AI 基礎模板

**檔案**：`scripts/battle/enemies/BaseEnemyAI.gd`（新建）

**程式碼**：
```gdscript
class_name BaseEnemyAI
extends Node

var owner_unit: BattleUnit = null  # 持有此 AI 的單位
var behavior_tag: String = ""

func _ready():
	owner_unit = get_parent()
	if owner_unit and owner_unit.data:
		behavior_tag = owner_unit.data.ai_behavior_tag

# 虛擬方法供子類覆蓋
func select_action(available_targets: Array[BattleUnit]) -> Dictionary:
	"""
	選擇敵人的下一步行動。
	返回 {"skill_id": String, "target": BattleUnit} 或類似結構
	"""
	return {}

func get_priority_targets(targets: Array[BattleUnit]) -> Array[BattleUnit]:
	"""
	根據敵人邏輯排列優先級。預設邏輯：優先低血量玩家
	"""
	if targets.is_empty():
		return []
	
	var sorted_targets = targets.duplicate()
	sorted_targets.sort_custom(func(a, b): return a.current_hp < b.current_hp)
	return sorted_targets
```

**設計理念**：
- 每個敵人家族可繼承此類
- 子類覆蓋 `select_action()` 實現家族特定邏輯
- `get_priority_targets()` 提供通用排序工具

---

### 4. WarriorEnemyAI.gd - 壓迫型敵人行為

**檔案**：`scripts/battle/enemies/WarriorEnemyAI.gd`（新建）

**程式碼**：
```gdscript
class_name WarriorEnemyAI
extends BaseEnemyAI

func select_action(available_targets: Array[BattleUnit]) -> Dictionary:
	"""
	壓迫型邏輯（REL-001）：
	- 回合 1-2：全力進攻
	- 回合 3+：進入冷卻期（防守或低壓）
	"""
	var targets = get_priority_targets(available_targets)
	if targets.is_empty():
		return {}
	
	var turn_count = get_turn_count()
	
	if turn_count <= 2:
		# 前 2 回合全力進攻
		return {
			"skill_id": "enemy_warrior_heavy_charge",
			"target": targets[0]
		}
	else:
		# 進入冷卻回合改為防守
		return {
			"skill_id": "enemy_warrior_guard",
			"target": null
		}

func get_turn_count() -> int:
	"""取得當前戰鬥回合數"""
	if owner_unit and owner_unit.has_meta("turn_count"):
		return owner_unit.get_meta("turn_count")
	return 0
```

**注意**：需在 BattleManager 或 BattleUnit 中追蹤 `turn_count`

---

### 5. TrapThrowerEnemyAI.gd - 地形殺型敵人行為

**檔案**：`scripts/battle/enemies/TrapThrowerEnemyAI.gd`（新建）

**程式碼**：
```gdscript
class_name TrapThrowerEnemyAI
extends BaseEnemyAI

func select_action(available_targets: Array[BattleUnit]) -> Dictionary:
	"""
	地形殺邏輯（REL-008）：
	- 第一段：推向地圖邊界
	- 第二段：靠邊界時執行投擲
	"""
	var targets = get_priority_targets(available_targets)
	if targets.is_empty():
		return {}
	
	var battle_grid = get_tree().get_first_node_in_group("battle_grid")
	if not battle_grid:
		return {}
	
	var target = targets[0]
	var is_near_edge = _is_near_map_edge(target.grid_pos, battle_grid.map_size)
	
	if is_near_edge and owner_unit.current_ap >= 3:
		# 邊界投擲（第二段）
		return {
			"skill_id": "enemy_trap_heavy_throw",
			"target_pos": target.grid_pos
		}
	elif owner_unit.current_ap >= 2:
		# 推向邊界（第一段）
		return {
			"skill_id": "enemy_trap_push",
			"target_pos": target.grid_pos
		}
	
	return {}

func _is_near_map_edge(pos: Vector2i, map_size: Vector2i) -> bool:
	"""檢查位置是否靠近地圖邊界"""
	var margin = 2
	return (pos.x < margin or pos.x > map_size.x - margin or
	        pos.y < margin or pos.y > map_size.y - margin)
```

**設計要點**：
- 分兩段邏輯（推移 → 投擲）
- 邊界檢查應提供可讀前兆（例如 UI 高亮）

---

### 6. ResonanceCoreEnemyAI.gd - 反應反制型敵人行為

**檔案**：`scripts/battle/enemies/ResonanceCoreEnemyAI.gd`（新建）

**程式碼**：
```gdscript
class_name ResonanceCoreEnemyAI
extends BaseEnemyAI

var reaction_count: int = 0  # 本回合元素反應計數

func select_action(available_targets: Array[BattleUnit]) -> Dictionary:
	"""
	反應反制邏輯（REL-009）：
	- 記錄本回合反應次數
	- 回合末根據反應次數決定反噬規模
	"""
	var targets = get_priority_targets(available_targets)
	if targets.is_empty():
		return {}
	
	# 簡化邏輯：根據反應次數決策
	if reaction_count >= 2:
		# 反應超過閾值，下一手立即反噬
		return {
			"skill_id": "enemy_resonance_retaliate",
			"target": targets[0]
		}
	else:
		# 低反應時繼續施加負面狀態
		return {
			"skill_id": "enemy_resonance_debuff",
			"target": targets[0]
		}

func on_enemy_reaction():
	"""外部調用：記錄本回合元素反應"""
	reaction_count += 1

func reset_reaction_count():
	"""回合開始時重置"""
	reaction_count = 0
```

**集成點**：StatusSystem 或 SurfaceSystem 觸發反應時呼叫 `on_enemy_reaction()`

---

### 7. EnemyAIFactory.gd - 敵人 AI 工廠

**檔案**：`scripts/battle/enemies/EnemyAIFactory.gd`（新建）

**程式碼**：
```gdscript
class_name EnemyAIFactory
extends Node

static func create_ai(behavior_tag: String) -> BaseEnemyAI:
	"""
	根據 behavior_tag 動態建立敵人 AI 實例
	"""
	match behavior_tag:
		"warrior":
			return WarriorEnemyAI.new()
		"trap_thrower":
			return TrapThrowerEnemyAI.new()
		"resonance_core":
			return ResonanceCoreEnemyAI.new()
		_:
			return BaseEnemyAI.new()
```

**使用場景**：在 BattleUnit 中動態建立敵人 AI

---

### 8. BattleUnit.gd - 整合敵人 AI

**檔案**：`scripts/units/BattleUnit.gd`

**修改位置**：`_ready()` 方法中

**新增程式碼**：
```gdscript
func _ready():
	# ... 既有初始化 ...
	
	# 敵人 AI 初始化（新增）
	if data and data.team == 1:  # 如果是敵人
		var ai = EnemyAIFactory.create_ai(data.ai_behavior_tag)
		ai.owner_unit = self
		add_child(ai)
```

**效果**：敵人實例化時自動取得對應 AI 邏輯

---

## CSV 欄位擴展

### unit_data.csv - 新增欄位

**位置**：在 `skills` 欄之後

**新增欄位**：
1. `enemy_family` — 敵人家族分類（壓迫型|防禦型|控場型|召喚型|干擾型|反機動型|資源封鎖型|地形殺型|反應反制型）
2. `core_question_rel` — 核心考題（REL-001 到 REL-009）
3. `level_band` — 難度階段（early|mid|late）
4. `ai_behavior_tag` — AI 行為標籤（warrior|trap_thrower|resonance_core 等）

**示例行**：
```
enemy_warrior,unit.enemy_warrior.name,敵方戰士,1,90,15,4,3,1,2,4,4,1,1,7,13,8,12,5,7,6,,壓迫型,REL-001,early,warrior
```

---

## 測試驗證清單

- [ ] UnitData.gd 新增屬性後編譯無誤
- [ ] UnitDataCsvLoader.gd 讀取新欄位時不拋出錯誤
- [ ] BaseEnemyAI 與子類可正常實例化
- [ ] BattleUnit._ready() 中敵人 AI 初始化成功
- [ ] enemy_warrior 在測試場景中行動邏輯符合預期
- [ ] EnemyAIFactory 動態建立敵人 AI 無誤

---

## 優先級與優化建議

1. **先完成 P0 + P1**：確保 CSV 擴展與基礎敵人生成無誤
2. **再做 P3 基礎架構**：BaseEnemyAI + BattleUnit 整合
3. **逐個實現敵人 AI**：先做 WarriorEnemyAI（最簡單），再做進階邏輯

