extends RefCounted
class_name EquipmentValidator

const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const EquipmentDataClass = preload("res://scripts/units/EquipmentData.gd")

const SLOT_DEFINITIONS := [
	{"key": "head", "type": EquipmentDataClass.EquipType.HEAD},
	{"key": "body", "type": EquipmentDataClass.EquipType.BODY},
	{"key": "hands", "type": EquipmentDataClass.EquipType.HANDS},
	{"key": "feet", "type": EquipmentDataClass.EquipType.FEET},
	{"key": "left_hand", "type": EquipmentDataClass.EquipType.LEFT_HAND},
	{"key": "right_hand", "type": EquipmentDataClass.EquipType.RIGHT_HAND},
	{"key": "necklace", "type": EquipmentDataClass.EquipType.NECKLACE},
	{"key": "ring_1", "type": EquipmentDataClass.EquipType.RING_1},
	{"key": "ring_2", "type": EquipmentDataClass.EquipType.RING_2},
	{"key": "cloak", "type": EquipmentDataClass.EquipType.CLOAK},
]

static func validate_unit(unit_data: UnitData) -> Dictionary:
	var report := {
		"unit_name": unit_data.get_display_name() if unit_data != null else "<null>",
		"issues": PackedStringArray(),
		"warnings": PackedStringArray(),
		"equipped_count": 0,
	}

	if unit_data == null:
		report["issues"].append("UnitData is null")
		return report

	var inventory: Inventory = unit_data.inventory
	if inventory == null:
		report["issues"].append("No inventory assigned")
		return report

	var slots: Dictionary = inventory.get_equipped_slot_map()

	var seen_ids: Dictionary = {}
	for slot_definition in SLOT_DEFINITIONS:
		var slot_name := String(slot_definition.get("key", ""))
		var equip_id := String(slots.get(slot_name, "")).strip_edges().to_lower()
		if equip_id.is_empty():
			continue

		report["equipped_count"] = int(report["equipped_count"]) + 1
		if seen_ids.has(equip_id):
			report["warnings"].append("Duplicate equip id on multiple slots: %s" % equip_id)
		seen_ids[equip_id] = true

		if not inventory.has_item(equip_id):
			report["issues"].append("%s slot equips '%s' but item not in inventory" % [slot_name, equip_id])

		var eq: EquipmentData = EquipmentDataCsvLoader.find_equipment(equip_id)
		if eq == null:
			report["issues"].append("%s slot equips unknown item id '%s'" % [slot_name, equip_id])
			continue

		var expected_type: int = int(slot_definition.get("type", EquipmentDataClass.EquipType.RIGHT_HAND))
		if not EquipmentDataClass.is_slot_compatible(expected_type, int(eq.equip_type)):
			report["issues"].append("%s slot has wrong type item '%s'" % [slot_name, equip_id])

		var attrs := _effective_attrs_without_slot(unit_data, slots, slot_name)
		var can_equip := eq.can_equip(
			int(attrs["str"]),
			int(attrs["dex"]),
			int(attrs["con"]),
			int(attrs["int"]),
			int(attrs["wis"]),
			int(attrs["cha"])
		)
		if not can_equip:
			report["issues"].append(
				"%s slot requirement failed for '%s' (need STR %d / DEX %d / CON %d / INT %d / WIS %d / CHA %d, got STR %d / DEX %d / CON %d / INT %d / WIS %d / CHA %d)" % [
					slot_name,
					equip_id,
					eq.req_str,
					eq.req_dex,
					eq.req_con,
					eq.req_int,
					eq.req_wis,
					eq.req_cha,
					int(attrs["str"]),
					int(attrs["dex"]),
					int(attrs["con"]),
					int(attrs["int"]),
					int(attrs["wis"]),
					int(attrs["cha"]),
				]
			)

	if int(report["equipped_count"]) == 0:
		report["warnings"].append("No equipment currently equipped")

	return report

static func _effective_attrs_without_slot(unit_data: UnitData, slots: Dictionary, ignore_slot: String) -> Dictionary:
	var out := {
		"str": int(unit_data.str_stat),
		"dex": int(unit_data.dex_stat),
		"con": int(unit_data.con_stat),
		"int": int(unit_data.int_stat),
		"wis": int(unit_data.wis_stat),
		"cha": int(unit_data.cha_stat),
	}

	for slot_name in slots.keys():
		if String(slot_name) == ignore_slot:
			continue
		var slot: Dictionary = slots[slot_name]
		var equip_id := String(slot.get("id", "")).strip_edges().to_lower()
		if equip_id.is_empty():
			continue
		var eq: EquipmentData = EquipmentDataCsvLoader.find_equipment(equip_id)
		if eq == null:
			continue
		out["str"] = int(out["str"]) + int(eq.bonus_str)
		out["dex"] = int(out["dex"]) + int(eq.bonus_dex)
		out["con"] = int(out["con"]) + int(eq.bonus_con)
		out["int"] = int(out["int"]) + int(eq.bonus_int)
		out["wis"] = int(out["wis"]) + int(eq.bonus_wis)
		out["cha"] = int(out["cha"]) + int(eq.bonus_cha)

	return out
