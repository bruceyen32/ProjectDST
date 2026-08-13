## SkillEffectModule.gd — 技能效果模組抽象基底
##
## 所有可組裝技能效果模組的基底類別。每個模組實作一個或多個生命週期 hook，
## SkillRuntimeBuilder 會在執行時依序呼叫模組鏈中的對應方法。
##
## 子類別必須覆寫 can_execute() 來宣告自己適用的技能條件。
## 其餘 hook 有預設空實作，不強制覆寫。

class_name SkillEffectModule
extends Resource

# ── 模組識別 ──────────────────────────────────────────────────
## 模組唯一識別名（如 "damage", "heal", "knockback"），用於 Inspector 顯示與除錯
@export var module_id: String = ""

## 模組顯示名稱（編輯器用，非玩家可見）
@export var display_name: String = ""

## 是否啟用此模組；可在編輯器暫時關閉不刪除
@export var enabled: bool = true

## 執行順序優先級（越小越先執行）；同優先級依 effects 陣列序
@export var execution_order: int = 0


# ── 生命週期 Hook ────────────────────────────────────────────

## 判斷此模組是否應在當前技能上執行。
## 子類別覆寫此方法，檢查 context.skill 屬性是否符合條件。
func can_execute(context: SkillExecutionContext) -> bool:
	return enabled


## 技能主邏輯：執行模組核心效果。
## 回傳 true 表示此模組為「終止型」——之後的模組不再執行。
func execute(context: SkillExecutionContext) -> bool:
	return false


## 在通用傷害迴圈之前執行（如投射物動畫、地表前置處理）。
func execute_pre_damage(context: SkillExecutionContext) -> void:
	pass


## 每個目標受到傷害後執行（如背刺加成、狀態疊加）。
func process_post_hit(context: SkillExecutionContext, target) -> void:
	pass


## 對可選目標格進行過濾（如只選空地、只選貼牆敵方）。
## 回傳過濾後的 cells 陣列。
func filter_targetable_cells(context: SkillExecutionContext, cells: Array) -> Array:
	return cells


## 判斷是否應跳過對特定目標的傷害（如牆刑只打貼牆目標）。
func should_skip_damage_target(context: SkillExecutionContext, target) -> bool:
	return false


## 是否應無視視線阻擋（由模組而非技能整體宣告）。
func should_ignore_line_of_sight(_context: SkillExecutionContext) -> bool:
	return false

## 主動位移模組覆寫此項；BattleManager 會以它統一處理定身限制。
func blocks_when_rooted(_context: SkillExecutionContext) -> bool:
	return false

## 高低差特殊近戰覆寫此項，略過通用「上下各一層」的預篩。
func bypasses_generic_melee_height_filter(_context: SkillExecutionContext) -> bool:
	return false


## 是否為兩階段技能（如傳送選點 → 執行）
func is_two_phase(_context: SkillExecutionContext) -> bool:
	return false


## 回傳第一階段可選格
func get_phase1_cells(_context: SkillExecutionContext) -> Array:
	return []


## 選定 phase1_cell 後回傳第二階段可選格
func begin_phase2(_context: SkillExecutionContext, _phase1_cell: Vector2i) -> Array:
	return []


## 執行第二階段
func execute_two_phase(context: SkillExecutionContext, final_cell: Vector2i) -> void:
	pass

## 一般跳下落地後的被動反應；僅由 SkillExecutor 的共用事件入口呼叫。
func on_jump_down(_context: SkillExecutionContext, _origin_cell: Vector2i, _landing_cell: Vector2i) -> void:
	pass

## 單位實際承受傷害後的被動反應。actual_damage 已包含減傷與轉移後的值。
func on_damage_taken(_context: SkillExecutionContext, _attacker, _actual_damage: int) -> void:
	pass

## 單位開始回合前的被動反應；可在此調整當回合 AP 上限。
func on_turn_start(_context: SkillExecutionContext) -> void:
	pass

## 單位回合結束時的被動反應。
func on_turn_end(_context: SkillExecutionContext) -> void:
	pass

## 回傳暫時 AP 上限修正，供 BattleManager 的共用 AP 入口查詢。
func get_temporary_ap_max_bonus(_context: SkillExecutionContext) -> int:
	return 0


# ── 回合更新 ──────────────────────────────────────────────────

## 每回合開始時呼叫（如倒數延遲爆炸、清除過期狀態）。
func advance_round(manager) -> void:
	pass


# ── 狀態清除 ──────────────────────────────────────────────────

## 清除所有由本模組管理的執行期狀態（場景重啟時）。
func clear_all_state(manager) -> void:
	pass


## 清除與指定 unit 相關的模組狀態（單位死亡/離場時）。
func clear_unit_state(manager, unit) -> void:
	pass
