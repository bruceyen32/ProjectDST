## EquipmentData.gd — 裝備資料定義
## 描述一件裝備的屬性需求、數值加成與授予技能

class_name EquipmentData
extends Resource

enum EquipType {
	HEAD,
	BODY,
	HANDS,
	FEET,
	LEFT_HAND,
	RIGHT_HAND,
	NECKLACE,
	RING_1,
	RING_2,
	CLOAK,
}

# ── 基本資訊 ──────────────────────────────────────────────────
@export var equipment_id: String = ""
@export var fallback_name: String = "Unknown Item"
@export var display_name_key: String = ""
@export var description_key: String = ""
@export var equip_type: EquipType = EquipType.RIGHT_HAND

# ── 屬性門檻（需滿足才可裝備，對應 GDD 4.1）────────────────────
@export_group("Requirements")
@export var req_str: int = 0
@export var req_dex: int = 0
@export var req_con: int = 0
@export var req_int: int = 0
@export var req_wis: int = 0
@export var req_cha: int = 0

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
@export var bonus_con: int = 0
@export var bonus_int: int = 0
@export var bonus_wis: int = 0
@export var bonus_cha: int = 0

# ── 授予技能（技能 ID 列表，對應 GDD 4.3）────────────────────────
@export_group("Skills")
@export var granted_skills: Array = []

func get_display_name() -> String:
	return GameText.text(display_name_key, fallback_name)

## 判斷裝備者是否滿足屬性門檻（傳入有效屬性值）
func can_equip(effective_str: int, effective_dex: int, effective_con: int, effective_int: int, effective_wis: int, effective_cha: int) -> bool:
	return (
		effective_str >= req_str
		and effective_dex >= req_dex
		and effective_con >= req_con
		and effective_int >= req_int
		and effective_wis >= req_wis
		and effective_cha >= req_cha
	)

static func is_slot_compatible(slot_type_value: int, item_type_value: int) -> bool:
	if slot_type_value == item_type_value:
		return true
	if _is_hand_slot(slot_type_value) and _is_hand_slot(item_type_value):
		return true
	if _is_ring_slot(slot_type_value) and _is_ring_slot(item_type_value):
		return true
	return false

static func _is_hand_slot(type_value: int) -> bool:
	return type_value == EquipType.LEFT_HAND or type_value == EquipType.RIGHT_HAND

static func _is_ring_slot(type_value: int) -> bool:
	return type_value == EquipType.RING_1 or type_value == EquipType.RING_2
