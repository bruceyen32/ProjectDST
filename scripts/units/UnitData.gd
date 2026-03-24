## UnitData.gd — 單位基礎數值資源
## 使用 Resource 系統，方便在編輯器中直接設定並儲存為 .tres 檔

class_name UnitData
extends Resource

const GameText = preload("res://scripts/localization/GameText.gd")

# ── 基本識別 ──────────────────────────────────────────────────
@export var unit_name: String = "Unknown"
@export var unit_name_key: String = "unit.unknown.name"
@export var team: int = 0                   # 0 = 玩家方，1 = 敵方

# ── 戰鬥核心屬性 ──────────────────────────────────────────────
@export_group("Combat Stats")
@export var max_hp: int = 100
@export var attack: int = 20               # 物理攻擊
@export var defense: int = 5              # 物理防禦
@export var move_range: int = 4           # 可移動格數（每回合）
@export var attack_range: int = 1         # 普攻射程（格數）
@export var jump_height: int = 2          # 可跨越高度差（預留地形高度用）

# ── AP 系統（對應 GDD 3.1）────────────────────────────────────
@export_group("AP System")
@export var max_ap: int = 4               # AP 上限
@export var ap_per_turn: int = 4          # 每回合起始回復 AP（可保留至最大 AP）
@export var move_ap_cost: int = 1         # 毎格移動消耗的 AP（舊制主要以 move_rate 為主）
@export var move_rate: int = 3            # 消耗 1 AP 可獲得的移動配額格數（GDD 3.6 MR）

# ── 速度（決定回合順序，對應 GDD 3.1 Initiative）─────────────
@export_group("Initiative")
@export var speed: int = 10               # 越高越先行動

# ── 技能列表 ──────────────────────────────────────────────────
@export_group("Skills")
@export var skills: Array = []           # 職業基礎技能（由 ClassDataLoader 填入）

# ── 職業系統（對應 GDD 4.2）──────────────────────────────────
@export_group("Class System")
@export var class_id: String = ""        # 職業 ID（對應 class_data.csv）；空 = 無職業

# ── 裝備技能（對應 GDD 4.3，預留）────────────────────────────
@export_group("Equipment")
@export var equipment_skills: Array = [] # 裝備詞綴注入的技能（目前為空，裝備系統完成後填充）

## 本回合全部可用技能 = 職業技能 + 裝備技能
func get_effective_skills() -> Array:
	return skills + equipment_skills

func get_display_name() -> String:
	return GameText.text(unit_name_key, unit_name)
