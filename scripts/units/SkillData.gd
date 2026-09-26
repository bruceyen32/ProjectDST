## SkillData.gd — 技能資源定義
## 描述一個主動技能的所有靜態屬性

class_name SkillData
extends Resource

const GameText = preload("res://scripts/localization/GameText.gd")

## 技能實作完成度標記，用於模組管線防護與企劃可見性。
enum ImplementationStatus {
	COMPLETE = 0,   # 功能已驗證；effects 非空時走模組管線，否則保留 legacy 執行
	PARTIAL  = 1,   # 部分實裝，缺功能或邊界處理不完整
	STUB     = 2,   # 佔位定義，無實際可執行內容
	DEPRECATED = 3,  # 已棄用，保留定義僅供向後相容
}

enum TargetType {
	SINGLE_ENEMY,    # 單體敵人
	SINGLE_ALLY,     # 單體友方
	AREA,            # 範圍（以目標格為中心的 AoE）
	SELF,            # 自身
	LINE,            # 直線穿透
}

enum DamageType {
	PHYSICAL,
	FIRE,
	ICE,
	LIGHTNING,
	HEAL,            # 負傷害（治療）
}

enum EffectPattern {
	SINGLE,
	FRONT_SWEEP_3,
	RIDGE_ARC,
}

enum TrajectoryType {
	NONE,
	LINEAR,
	PARABOLIC,
}

## 直線技能可選擇固定六方向，或依指定格形成最短路徑後延伸。
enum LinePathMode {
	FIXED_DIRECTION,
	TARGET_SHORTEST_EXTEND,
}

# ── 基本資訊 ──────────────────────────────────────────────────
@export var skill_name: String = "Attack"
@export var skill_name_key: String = "skill.attack.name"
@export var description: String = ""
@export var description_key: String = "skill.attack.desc"
@export var icon: Texture2D

# ── 實作狀態 ──────────────────────────────────────────────────
## 標記此技能的功能完成度；只有 COMPLETE 且 effects 非空時才走模組管線。
@export var implementation_status: ImplementationStatus = ImplementationStatus.COMPLETE

## 被動技能保留在單位技能清單供戰鬥邏輯查詢，但不建立可施放按鈕。
@export var is_passive: bool = false

# ── 模組化效果鏈 ──────────────────────────────────────────────
## 有序的技能效果模組陣列。若為空則沿用傳統職業 Logic（SkillExecutor）。
## 非空時 SkillRuntimeBuilder 依序呼叫每個模組的對應生命週期 hook。
@export var effects: Array = []

# ── 行動點數消耗（對應 GDD 3.1）──────────────────────────────
@export_group("AP Cost")
@export var ap_cost: int = 1
@export var cooldown_turns: int = 0

# ── 射程與範圍 ────────────────────────────────────────────────
@export_group("Range")
@export var range: int = 1               # 施放距離（曼哈頓距離）
@export var area_radius: int = 0         # AoE 半徑（0 = 單格）
@export var target_type: TargetType = TargetType.SINGLE_ENEMY
@export var effect_pattern: EffectPattern = EffectPattern.SINGLE
## 前方扇形的縱深；1 為相鄰三格，2 則額外延伸正前方一排。
@export_range(1, 4) var front_sweep_depth: int = 1
@export var trajectory_type: TrajectoryType = TrajectoryType.NONE
## 直線技能的橫向寬度；1 為中心線，3 為中心線加左右各一格。
@export_range(1, 5) var line_width: int = 1
## TARGET_SHORTEST_EXTEND：以施放者至指定格決定整體射線，取同線最遠格後產生完整最短六角路徑。
@export var line_path_mode: LinePathMode = LinePathMode.FIXED_DIRECTION

# ── 傷害 ──────────────────────────────────────────────────────
@export_group("Damage")
@export var damage_type: DamageType = DamageType.PHYSICAL
@export var base_damage: int = 30        # 基礎傷害值
@export var damage_multiplier: float = 1.0  # 乘以施放者的 attack 後取結果
## Runtime semantic tags used by enemy traits and other cross-system rules.
## CSV loading merges the existing skill-tag alignment table with damage_type.
@export var effect_tags: PackedStringArray = PackedStringArray()

# ── 位移效果（對應 GDD 3.2）──────────────────────────────────
@export_group("Displacement")
@export var knockback_force: int = 0     # 推擊格數（正 = 遠離，負 = 拉近）

# ── 地表效果（對應 GDD 3.3）──────────────────────────────────
@export_group("Surface Effects")
@export var can_target_empty_cell: bool = false  # 是否可對空地施放（無敵單位）
@export var ignore_line_of_sight: bool = false   # 是否無視視線阻擋（如相位迫擊）
@export var surface_effect: String = ""  # 轉換地表 ID（空 = 無效果；例 "fire" 將油汙轉為火海）
@export var surface_effect_when_hit: String = ""  # 擊中地表後轉換為（例 "fire"）

func get_display_name() -> String:
	return GameText.text(skill_name_key, skill_name)

func get_display_description() -> String:
	return GameText.text(description_key, description)
