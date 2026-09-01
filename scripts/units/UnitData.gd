## UnitData.gd — 單位基礎數值資源
## 使用 Resource 系統，方便在編輯器中直接設定並儲存為 .tres 檔

class_name UnitData
extends Resource

const GameText = preload("res://scripts/localization/GameText.gd")
const UnitVisualDataLoader = preload("res://scripts/units/UnitVisualDataLoader.gd")

# 攻擊軌跡類型
enum AttackTrajectory {
	LINEAR,     # Linear（被地形、高度阻擋）
	PARABOLIC   # 拋物（無視地形，但受高度限制）
}

# ── 基本識別 ──────────────────────────────────────────────────
@export var unit_id: String = ""
@export var unit_name: String = "Unknown"
@export var unit_name_key: String = "unit.unknown.name"
@export var team: int = 0                   # 0 = 玩家方，1 = 敵方
## 對應 resources/visual/units/unit_visual_catalog.csv 的 visual_id；空 = 嘗試 unit 同名或膠囊 fallback
@export var visual_id: String = ""

# ── 戰鬥核心屬性 ──────────────────────────────────────────────
@export_group("Combat Stats")
@export var max_hp: int = 100
@export var attack: int = 20               # 物理攻擊
@export var defense: int = 5              # 物理防禦
@export var move_range: int = 4           # 可移動格數（每回合）
@export var attack_range: int = 1         # 普攻射程（格數）
@export var attack_trajectory: int = AttackTrajectory.LINEAR  # 攻擊軌跡類型（Linear/拋物）
@export var jump_height: int = 2          # 可跨越高度差（預留地形高度用）
@export var is_flying: bool = false       # 飛行單位可跨越深水/深淵，且無視地勢高低差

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

# ── 敵人設計層標籤（Roguelite 出題/生成）────────────────────
@export_group("Enemy Design")
@export var enemy_family: String = ""     # 敵人家族（壓迫型/防禦型/控場型...）
@export var core_question_rel: String = "" # 核心考題（REL-001 ~ REL-009）
@export var level_band: String = ""       # 出現段位（early/mid/late）
@export_subgroup("Combat Identity")
@export var creature_type: String = ""    # humanoid/animal/mechanical/elemental/undead/spirit/flora
@export var combat_role: String = ""      # pressure/guardian/skirmisher/controller/support/execution/core
@export var environment_profile: String = "none"
@export var threat_tier: String = ""      # minion/standard/elite/boss
@export var enemy_trait_profile_id: String = ""
@export var enemy_trait_profile: EnemyTraitProfile = null
@export_subgroup("AI Configuration")
@export var ai_config_id: String = ""     # 對應 EnemyAIUnitConfigCatalog；CSV 載入時解析
@export var ai_config: EnemyAIUnitConfig = null # Inspector 可直接指定，優先於下列舊欄位
## 以下欄位保留給舊 CSV 與缺少 AI config 時的 fallback。
@export_subgroup("Legacy AI Fallback")
@export var ai_behavior_tag: String = ""  # AI 行為標籤（warrior/trap_thrower/...）
@export var ai_profile_id: String = ""    # 共用 AI profile；空值時由 ai_behavior_tag 映射
@export var ai_modifier_ids: Array[String] = [] # 疊加在共用 profile 上的單位專屬行為

# ── 核心屬性（對應 GDD 4.1 六大屬性門檻系統）─────────────────
@export_group("Attributes")
@export var str_stat: int = 0            # 力量（重甲/巨劍門檻、影響物理負重）
@export var dex_stat: int = 0            # 敏捷（輕甲/匕首門檻、影響機動力）
@export var con_stat: int = 0            # 體質（最大生命、地表抗性、負重）
@export var int_stat: int = 0            # 智力（法杖/魔導書門檻、影響元素效果）
@export var wis_stat: int = 0            # 感知/睿智（視線、治療、洞察）
@export var cha_stat: int = 0            # 魅力（光環、說服、AP移轉效率）

# ── 有效數值查詢 ─────────────────────────────────────────────

func get_effective_max_hp() -> int:
	return max_hp

func get_effective_attack() -> int:
	return attack

func get_effective_defense() -> int:
	return defense

func get_effective_move_range() -> int:
	return move_range

func get_effective_speed() -> int:
	return speed

func get_effective_str() -> int:
	return str_stat

func get_effective_dex() -> int:
	return dex_stat

func get_effective_con() -> int:
	return con_stat

func get_effective_int() -> int:
	return int_stat

func get_effective_wis() -> int:
	return wis_stat

func get_effective_cha() -> int:
	return cha_stat

## 本回合可用技能只由職業與遠征狀態提供。
func get_effective_skills() -> Array:
	return skills.duplicate()

func get_display_name() -> String:
	return GameText.text(unit_name_key, unit_name)


## 解析單位視覺資料；無 catalog 時回傳 null（BattleUnit 維持膠囊 fallback）
func get_visual_data() -> UnitVisualData:
	var key := visual_id.strip_edges()
	if key == "":
		return null
	return UnitVisualDataLoader.find_visual(key)
