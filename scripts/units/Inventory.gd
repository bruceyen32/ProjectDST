## Inventory.gd — 角色背包與裝備欄位管理
## 紀錄角色持有的所有裝備ID，以及三個裝備槽（武器/防具/配件）的狀態

class_name Inventory
extends Resource

const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const EquipmentData = preload("res://scripts/units/EquipmentData.gd")

# ── 背包（持有的裝備 ID 列表）────────────────────────────────────
@export var items: Array = []

# ── 裝備槽（空字串 = 未裝備）────────────────────────────────────
@export var equipped_weapon: String = ""
@export var equipped_armor: String = ""
@export var equipped_accessory: String = ""

# ── 裝備操作 ─────────────────────────────────────────────────────

## 將指定 ID 的裝備放入對應槽位。
## 裝備必須在背包中（items），否則視為非法操作並警告。
func equip(equipment_id: String, equip_type: EquipmentData.EquipType) -> void:
	if not has_item(equipment_id):
		push_warning("Inventory.equip: '%s' not in inventory" % equipment_id)
		return
	match equip_type:
		EquipmentData.EquipType.WEAPON:    equipped_weapon    = equipment_id
		EquipmentData.EquipType.ARMOR:     equipped_armor     = equipment_id
		EquipmentData.EquipType.ACCESSORY: equipped_accessory = equipment_id

## 卸下指定槽位的裝備（不從背包移除）
func unequip(equip_type: EquipmentData.EquipType) -> void:
	match equip_type:
		EquipmentData.EquipType.WEAPON:    equipped_weapon    = ""
		EquipmentData.EquipType.ARMOR:     equipped_armor     = ""
		EquipmentData.EquipType.ACCESSORY: equipped_accessory = ""

## 直接以槽位對應的裝備 ID 設定（不需要在背包中）;用於初始化角色預設裝備
func force_equip(equipment_id: String, equip_type: EquipmentData.EquipType) -> void:
	match equip_type:
		EquipmentData.EquipType.WEAPON:    equipped_weapon    = equipment_id
		EquipmentData.EquipType.ARMOR:     equipped_armor     = equipment_id
		EquipmentData.EquipType.ACCESSORY: equipped_accessory = equipment_id

# ── 查詢 ──────────────────────────────────────────────────────────

## 回傳目前已裝備的所有 ID（不含空字串）
func get_equipped_ids() -> Array:
	var ids: Array = []
	if equipped_weapon    != "": ids.append(equipped_weapon)
	if equipped_armor     != "": ids.append(equipped_armor)
	if equipped_accessory != "": ids.append(equipped_accessory)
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
	var eq_id: String = ""
	match equip_type:
		EquipmentData.EquipType.WEAPON:    eq_id = equipped_weapon
		EquipmentData.EquipType.ARMOR:     eq_id = equipped_armor
		EquipmentData.EquipType.ACCESSORY: eq_id = equipped_accessory
	if eq_id == "":
		return null
	return EquipmentDataCsvLoader.find_equipment(eq_id)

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
	if equipped_weapon    == equipment_id: equipped_weapon    = ""
	if equipped_armor     == equipment_id: equipped_armor     = ""
	if equipped_accessory == equipment_id: equipped_accessory = ""
