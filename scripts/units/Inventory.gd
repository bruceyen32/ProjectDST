## Inventory.gd — 角色背包與裝備欄位管理
## 紀錄角色持有的所有裝備ID，以及十個裝備槽的狀態

class_name Inventory
extends Resource

const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const EquipmentData = preload("res://scripts/units/EquipmentData.gd")

# ── 背包（持有的裝備 ID 列表）────────────────────────────────────
@export var items: Array = []

# ── 裝備槽（空字串 = 未裝備）────────────────────────────────────
@export var equipped_slots: Dictionary = {
	"head": "",
	"body": "",
	"hands": "",
	"feet": "",
	"left_hand": "",
	"right_hand": "",
	"necklace": "",
	"ring_1": "",
	"ring_2": "",
	"cloak": "",
}

# ── 裝備操作 ─────────────────────────────────────────────────────

## 將指定 ID 的裝備放入對應槽位。
## 裝備必須在背包中（items），否則視為非法操作並警告。
func equip(equipment_id: String, equip_type: EquipmentData.EquipType) -> void:
	if not has_item(equipment_id):
		push_warning("Inventory.equip: '%s' not in inventory" % equipment_id)
		return
	set_equipped_id(equip_type, equipment_id)

## 卸下指定槽位的裝備（不從背包移除）
func unequip(equip_type: EquipmentData.EquipType) -> void:
	set_equipped_id(equip_type, "")

## 直接以槽位對應的裝備 ID 設定（不需要在背包中）;用於初始化角色預設裝備
func force_equip(equipment_id: String, equip_type: EquipmentData.EquipType) -> void:
	set_equipped_id(equip_type, equipment_id)

func set_equipped_id(equip_type: EquipmentData.EquipType, equipment_id: String) -> void:
	var slot_key := get_slot_key(equip_type)
	if slot_key.is_empty():
		return
	equipped_slots[slot_key] = equipment_id.strip_edges().to_lower()

func get_equipped_id(equip_type: EquipmentData.EquipType) -> String:
	var slot_key := get_slot_key(equip_type)
	if slot_key.is_empty():
		return ""
	return String(equipped_slots.get(slot_key, "")).strip_edges().to_lower()

# ── 查詢 ──────────────────────────────────────────────────────────

## 回傳目前已裝備的所有 ID（不含空字串）
func get_equipped_ids() -> Array:
	var ids: Array = []
	for slot_key in equipped_slots.keys():
		var equipped_id := String(equipped_slots.get(slot_key, "")).strip_edges().to_lower()
		if not equipped_id.is_empty():
			ids.append(equipped_id)
	return ids

## 回傳目前已裝備的所有 EquipmentData 物件（自動從 Loader 查詢）
func get_equipped_data() -> Array:
	var result: Array = []
	for eq_id in get_equipped_ids():
		var eq: EquipmentData = EquipmentDataCsvLoader.find_equipment(eq_id)
		if eq != null:
			result.append(eq)
	return result

## 取得目前裝備槽位的 EquipmentData（傳入 EquipType）
func get_equipped(equip_type: EquipmentData.EquipType) -> EquipmentData:
	var eq_id := get_equipped_id(equip_type)
	if eq_id == "":
		return null
	return EquipmentDataCsvLoader.find_equipment(eq_id)

func get_equipped_slot_map() -> Dictionary:
	return equipped_slots.duplicate(true)

## 背包是否含有指定裝備
func has_item(equipment_id: String) -> bool:
	return equipment_id in items

# ── 背包管理 ─────────────────────────────────────────────────────

## 將裝備加入背包（已有則不重複添加）
func add_item(equipment_id: String) -> void:
	if not has_item(equipment_id):
		items.append(equipment_id)

## 從背包移除裝備（若已裝備亦自動卸下）
func remove_item(equipment_id: String) -> void:
	items.erase(equipment_id)
	# 若裝備在槽位上，同步卸下
	for slot_key in equipped_slots.keys():
		if String(equipped_slots.get(slot_key, "")).strip_edges().to_lower() == equipment_id:
			equipped_slots[slot_key] = ""

static func get_slot_key(equip_type: EquipmentData.EquipType) -> String:
	match equip_type:
		EquipmentData.EquipType.HEAD:
			return "head"
		EquipmentData.EquipType.BODY:
			return "body"
		EquipmentData.EquipType.HANDS:
			return "hands"
		EquipmentData.EquipType.FEET:
			return "feet"
		EquipmentData.EquipType.LEFT_HAND:
			return "left_hand"
		EquipmentData.EquipType.RIGHT_HAND:
			return "right_hand"
		EquipmentData.EquipType.NECKLACE:
			return "necklace"
		EquipmentData.EquipType.RING_1:
			return "ring_1"
		EquipmentData.EquipType.RING_2:
			return "ring_2"
		EquipmentData.EquipType.CLOAK:
			return "cloak"
	return ""
