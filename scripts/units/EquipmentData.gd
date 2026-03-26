## EquipmentData.gd — 裝備資料定義
## 描述一件裝備的屬性需求、數值加成與授予技能

class_name EquipmentData
extends Resource

enum EquipType {
	WEAPON,      # 武器（影響攻擊）
	ARMOR,       # 防具（影響防禦與HP）
	ACCESSORY,   # 配件（機動、速度等雜項加成）
}

# ── 基本資訊 ──────────────────────────────────────────────────
@export var equipment_id: String = ""
@export var fallback_name: String = "Unknown Item"
@export var display_name_key: String = ""
@export var description_key: String = ""
@export var equip_type: EquipType = EquipType.WEAPON

# ── 屬性門檻（需滿足才可裝備，對應 GDD 4.1）────────────────────
@export_group("Requirements")
@export var req_str: int = 0
@export var req_dex: int = 0
@export var req_int: int = 0

# ── 數值加成 ──────────────────────────────────────────────────
@export_group("Stat Bonuses")
@export var bonus_max_hp: int = 0
@export var bonus_attack: int = 0
@export var bonus_defense: int = 0
@export var bonus_move_range: int = 0
@export var bonus_speed: int = 0

# ── 核心屬性加成（裝備可作為跨界「踏腳石」，對應 GDD 4.1 備註）──
@export_group("Attribute Bonuses")
@export var bonus_str: int = 0
@export var bonus_dex: int = 0
@export var bonus_int: int = 0

# ── 授予技能（技能 ID 列表，對應 GDD 4.3）────────────────────────
@export_group("Skills")
@export var granted_skills: Array = []

func get_display_name() -> String:
	return GameText.text(display_name_key, fallback_name)

## 判斷裝備者是否滿足屬性門檻（傳入有效屬性值）
func can_equip(effective_str: int, effective_dex: int, effective_int: int) -> bool:
	return effective_str >= req_str and effective_dex >= req_dex and effective_int >= req_int
