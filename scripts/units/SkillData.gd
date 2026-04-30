## SkillData.gd — 技能資源定義
## 描述一個主動技能的所有靜態屬性

class_name SkillData
extends Resource

const GameText = preload("res://scripts/localization/GameText.gd")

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
}

enum TrajectoryType {
	NONE,
	LINEAR,
	PARABOLIC,
}

# ── 基本資訊 ──────────────────────────────────────────────────
@export var skill_name: String = "Attack"
@export var skill_name_key: String = "skill.attack.name"
@export var description: String = ""
@export var description_key: String = "skill.attack.desc"
@export var icon: Texture2D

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
@export var trajectory_type: TrajectoryType = TrajectoryType.NONE

# ── 傷害 ──────────────────────────────────────────────────────
@export_group("Damage")
@export var damage_type: DamageType = DamageType.PHYSICAL
@export var base_damage: int = 30        # 基礎傷害值
@export var damage_multiplier: float = 1.0  # 乘以施放者的 attack 後取結果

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
