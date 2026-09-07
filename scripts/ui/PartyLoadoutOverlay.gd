extends CanvasLayer
class_name PartyLoadoutOverlay

signal closed

const EquipmentDataCsvLoader = preload("res://scripts/units/EquipmentDataCsvLoader.gd")
const EquipmentDataClass = preload("res://scripts/units/EquipmentData.gd")
const UnitDataCsvLoader = preload("res://scripts/units/UnitDataCsvLoader.gd")
const SkillDataCsvLoader = preload("res://scripts/units/SkillDataCsvLoader.gd")
const EquipmentDropSlotScene = preload("res://scenes/ui/EquipmentDropSlot.tscn")
const InventoryItemCellScene = preload("res://scenes/ui/InventoryItemCell.tscn")
const UNIT_DATA_CSV := "res://resources/units/unit_data.csv"

const SLOT_DEFINITIONS := [
	{"label": "頭", "type": EquipmentDataClass.EquipType.HEAD},
	{"label": "身", "type": EquipmentDataClass.EquipType.BODY},
	{"label": "手", "type": EquipmentDataClass.EquipType.HANDS},
	{"label": "腳", "type": EquipmentDataClass.EquipType.FEET},
	{"label": "左手武", "type": EquipmentDataClass.EquipType.LEFT_HAND},
	{"label": "右手武", "type": EquipmentDataClass.EquipType.RIGHT_HAND},
	{"label": "項鍊", "type": EquipmentDataClass.EquipType.NECKLACE},
	{"label": "戒指1", "type": EquipmentDataClass.EquipType.RING_1},
	{"label": "戒指2", "type": EquipmentDataClass.EquipType.RING_2},
	{"label": "披風", "type": EquipmentDataClass.EquipType.CLOAK},
]

@onready var EventBus: Node = get_node("/root/EventBus")
@onready var _status_label: Label = %StatusLabel
@onready var _party_row: HBoxContainer = %PartyRow
@onready var _bag_grid: GridContainer = %BagGrid
@onready var _bag_drop_area: PanelContainer = %BagDropArea

var _unit_data_by_id: Dictionary = {}
var _party_ids: PackedStringArray = PackedStringArray()
var _bag_items: Array[String] = []
var _slot_controls: Dictionary = {}
var _original_tooltip_delay: float = 0.5

func _ready() -> void:
	%CloseBtn.pressed.connect(_close_overlay)
	_bag_drop_area.connect("equipped_item_dropped", _on_bag_drop_area_item_dropped)

func open_with_party(unit_data_by_id: Dictionary) -> void:
	_original_tooltip_delay = ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5)
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", 0.0)
	_unit_data_by_id = unit_data_by_id
	if EventBus != null and EventBus.has_method("ensure_party_loadout_state"):
		EventBus.ensure_party_loadout_state(_unit_data_by_id)
	if EventBus != null and EventBus.has_method("get_party_unit_ids"):
		_party_ids = EventBus.get_party_unit_ids()
	_ensure_party_unit_data_complete()
	if EventBus != null and EventBus.has_method("ensure_party_loadout_state"):
		EventBus.ensure_party_loadout_state(_unit_data_by_id)
	if EventBus != null and EventBus.has_method("get_party_shared_bag_items"):
		var items: Variant = EventBus.get_party_shared_bag_items()
		if typeof(items) == TYPE_ARRAY:
			_bag_items = items.duplicate()
	_refresh_all()
	visible = true

func _refresh_all() -> void:
	_refresh_party_panels()
	_refresh_bag_grid()

func _refresh_party_panels() -> void:
	for child in _party_row.get_children():
		child.queue_free()
	_slot_controls.clear()
	var roguelite_run: Node = get_node_or_null("/root/RogueliteRun")

	for unit_id in _party_ids:
		var uid := String(unit_id).strip_edges().to_lower()
		if not _unit_data_by_id.has(uid):
			continue
		var unit_data: UnitData = _unit_data_by_id[uid]
		if unit_data == null:
			continue
		if unit_data.inventory == null:
			unit_data.inventory = Inventory.new()

		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(150, 0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_party_row.add_child(card)

		var content := VBoxContainer.new()
		content.add_theme_constant_override("separation", 4)
		card.add_child(content)

		var name_label := Label.new()
		name_label.text = unit_data.get_display_name()
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(name_label)

		var starting_choices: Array = roguelite_run.get_starting_skill_candidates(uid) if roguelite_run != null and roguelite_run.has_method("get_starting_skill_candidates") else []
		if not starting_choices.is_empty():
			var starting_skill_label := Label.new()
			starting_skill_label.text = "起始技能"
			starting_skill_label.add_theme_font_size_override("font_size", 9)
			content.add_child(starting_skill_label)
			var first_option := OptionButton.new()
			var second_option := OptionButton.new()
			first_option.add_theme_font_size_override("font_size", 9)
			second_option.add_theme_font_size_override("font_size", 9)
			first_option.add_item("核心 1")
			second_option.add_item("核心 2")
			for skill_id in starting_choices:
				var skill = SkillDataCsvLoader.load_skill(String(skill_id))
				var display_name := skill.get_display_name() if skill != null else String(skill_id)
				first_option.add_item(display_name)
				second_option.add_item(display_name)
				first_option.set_item_metadata(first_option.item_count - 1, skill_id)
				second_option.set_item_metadata(second_option.item_count - 1, skill_id)
			var current_slots: Array = roguelite_run.get_party_skill_slots(uid) if roguelite_run != null and roguelite_run.has_method("get_party_skill_slots") else []
			if current_slots.size() >= 2:
				first_option.select(maxi(0, starting_choices.find(String(current_slots[0])) + 1))
				second_option.select(maxi(0, starting_choices.find(String(current_slots[1])) + 1))
			first_option.item_selected.connect(func(_index: int) -> void:
				if first_option.selected <= 0 or second_option.selected <= 0:
					return
				roguelite_run.set_starting_skill_pair(uid, String(first_option.get_item_metadata(first_option.selected)), String(second_option.get_item_metadata(second_option.selected)))
				_refresh_all()
			)
			second_option.item_selected.connect(func(_index: int) -> void:
				if first_option.selected <= 0 or second_option.selected <= 0:
					return
				roguelite_run.set_starting_skill_pair(uid, String(first_option.get_item_metadata(first_option.selected)), String(second_option.get_item_metadata(second_option.selected)))
				_refresh_all()
			)
			content.add_child(first_option)
			content.add_child(second_option)

		var stat_label := Label.new()
		stat_label.text = "STR %d DEX %d CON %d\nINT %d WIS %d CHA %d" % [
			int(unit_data.get_effective_str()),
			int(unit_data.get_effective_dex()),
			int(unit_data.get_effective_con()),
			int(unit_data.get_effective_int()),
			int(unit_data.get_effective_wis()),
			int(unit_data.get_effective_cha()),
		]
		stat_label.add_theme_font_size_override("font_size", 8)
		stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stat_label.modulate = Color(0.8, 0.86, 0.94, 1.0)
		content.add_child(stat_label)

		var swap_hands_btn := Button.new()
		swap_hands_btn.text = "雙手交換"
		swap_hands_btn.custom_minimum_size = Vector2(0, 24)
		swap_hands_btn.add_theme_font_size_override("font_size", 9)
		swap_hands_btn.pressed.connect(func() -> void:
			_swap_hands(uid)
		)
		content.add_child(swap_hands_btn)

		var slots := GridContainer.new()
		slots.columns = 2
		slots.add_theme_constant_override("h_separation", 4)
		slots.add_theme_constant_override("v_separation", 4)
		slots.size_flags_vertical = Control.SIZE_EXPAND_FILL
		content.add_child(slots)

		for slot_definition in SLOT_DEFINITIONS:
			_add_slot(
				slots,
				uid,
				String(slot_definition.get("label", "")),
				int(slot_definition.get("type", EquipmentDataClass.EquipType.RIGHT_HAND)),
				unit_data.inventory.get_equipped_id(int(slot_definition.get("type", EquipmentDataClass.EquipType.RIGHT_HAND)))
			)

func _ensure_party_unit_data_complete() -> void:
	if _party_ids.is_empty():
		return
	var all_units: Dictionary = UnitDataCsvLoader.load_units(UNIT_DATA_CSV)
	for unit_id in _party_ids:
		var uid := String(unit_id).strip_edges().to_lower()
		if uid.is_empty():
			continue
		if _unit_data_by_id.has(uid):
			continue
		if all_units.has(uid):
			_unit_data_by_id[uid] = all_units[uid]

func _add_slot(parent: GridContainer, unit_id: String, title: String, equip_type: int, equipped_id: String) -> void:
	var slot := EquipmentDropSlotScene.instantiate() as EquipmentDropSlot
	slot.slot_title = title
	slot.unit_id = unit_id
	slot.equip_type = equip_type
	slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slot.item_dropped.connect(_on_slot_item_dropped)
	slot.unequip_requested.connect(_on_slot_unequip_requested)
	parent.add_child(slot)

	var equip_id := String(equipped_id).strip_edges().to_lower()
	if equip_id.is_empty():
		slot.set_equipped_visual("(空)", _make_icon_for_type(equip_type, "empty"), "", "%s\n尚未裝備" % title)
	else:
		var eq = EquipmentDataCsvLoader.find_equipment(equip_id)
		if eq == null:
			slot.set_equipped_visual("%s" % equip_id, _make_icon_for_type(equip_type, equip_id), equip_id, "%s\nID: %s" % [title, equip_id])
		else:
			slot.set_equipped_visual(eq.get_display_name(), _make_icon_for_type(equip_type, equip_id), equip_id, _build_item_tooltip(eq, title))

	_slot_controls["%s:%d" % [unit_id, equip_type]] = slot

func _refresh_bag_grid() -> void:
	for child in _bag_grid.get_children():
		child.queue_free()

	for i in range(_bag_items.size()):
		var item_id := String(_bag_items[i]).strip_edges().to_lower()
		if item_id.is_empty():
			continue
		var eq = EquipmentDataCsvLoader.find_equipment(item_id)
		var display := item_id
		var equip_type: int = EquipmentDataClass.EquipType.RIGHT_HAND
		if eq != null:
			display = eq.get_display_name()
			equip_type = int(eq.equip_type)

		var cell := InventoryItemCellScene.instantiate() as InventoryItemCell
		cell.setup(item_id, i, display, _make_icon_for_type(equip_type, item_id), _build_item_tooltip(eq, _slot_name_for_type(equip_type)))
		_bag_grid.add_child(cell)

func _on_slot_item_dropped(unit_id: String, equip_type: int, payload: Dictionary) -> void:
	var item_id := String(payload.get("item_id", "")).strip_edges().to_lower()
	var bag_index := int(payload.get("bag_index", -1))
	if item_id.is_empty() or bag_index < 0 or bag_index >= _bag_items.size():
		_status_label.text = "拖曳資料異常，裝備失敗。"
		return
	if String(_bag_items[bag_index]).strip_edges().to_lower() != item_id:
		_status_label.text = "背包資料已更新，請重試拖曳。"
		_refresh_all()
		return

	if not _unit_data_by_id.has(unit_id):
		_status_label.text = "找不到角色資料：%s" % unit_id
		return
	var unit_data: UnitData = _unit_data_by_id[unit_id]
	if unit_data == null:
		_status_label.text = "角色資料空白：%s" % unit_id
		return
	if unit_data.inventory == null:
		unit_data.inventory = Inventory.new()

	var eq = EquipmentDataCsvLoader.find_equipment(item_id)
	if eq == null:
		_status_label.text = "未知裝備 ID：%s" % item_id
		return
	if not EquipmentDataClass.is_slot_compatible(equip_type, int(eq.equip_type)):
		_status_label.text = "裝備類型不符，無法放入此槽位。"
		return

	var attrs := _effective_attrs_without_slot(unit_data, equip_type)
	if not eq.can_equip(
		int(attrs["str"]),
		int(attrs["dex"]),
		int(attrs["con"]),
		int(attrs["int"]),
		int(attrs["wis"]),
		int(attrs["cha"])
	):
		_status_label.text = "條件不符合：%s 需求 %s" % [eq.get_display_name(), _format_requirements(eq)]
		return

	var inv: Inventory = unit_data.inventory
	var old_id := _get_equipped_id_by_type(inv, equip_type)
	if not old_id.is_empty():
		inv.remove_item(old_id)
		_bag_items.append(old_id)

	_bag_items.remove_at(bag_index)
	inv.add_item(item_id)
	inv.equip(item_id, equip_type)
	_status_label.text = "%s 裝備了 %s" % [unit_data.get_display_name(), eq.get_display_name()]
	_commit_bag_to_eventbus()
	_refresh_all()

func _on_bag_drop_area_item_dropped(payload: Dictionary) -> void:
	var item_id := String(payload.get("item_id", "")).strip_edges().to_lower()
	var unit_id := String(payload.get("unit_id", "")).strip_edges().to_lower()
	var equip_type := int(payload.get("equip_type", -1))
	if item_id.is_empty() or unit_id.is_empty() or equip_type < 0:
		_status_label.text = "拖回背包的資料異常。"
		return
	if not _unit_data_by_id.has(unit_id):
		_status_label.text = "找不到裝備來源角色。"
		return
	var unit_data: UnitData = _unit_data_by_id[unit_id]
	if unit_data == null or unit_data.inventory == null:
		_status_label.text = "來源角色沒有可用的裝備資料。"
		return
	var inv: Inventory = unit_data.inventory
	var equipped_id := inv.get_equipped_id(equip_type)
	if equipped_id != item_id:
		_status_label.text = "裝備狀態已更新，請重試拖曳。"
		_refresh_all()
		return
	inv.unequip(equip_type)
	if not _bag_items.has(item_id):
		_bag_items.append(item_id)
	_commit_bag_to_eventbus()
	_status_label.text = "%s 已將 %s 放回背包。" % [unit_data.get_display_name(), item_id]
	_refresh_all()

func _on_slot_unequip_requested(unit_id: String, equip_type: int) -> void:
	if not _unit_data_by_id.has(unit_id):
		return
	var unit_data: UnitData = _unit_data_by_id[unit_id]
	if unit_data == null or unit_data.inventory == null:
		return
	var inv: Inventory = unit_data.inventory
	var equipped_id := inv.get_equipped_id(equip_type)
	if equipped_id.is_empty():
		_status_label.text = "%s 的該槽位目前沒有裝備。" % unit_data.get_display_name()
		return
	inv.unequip(equip_type)
	if not _bag_items.has(equipped_id):
		_bag_items.append(equipped_id)
	_commit_bag_to_eventbus()
	_status_label.text = "%s 卸下了 %s" % [unit_data.get_display_name(), equipped_id]
	_refresh_all()

func _swap_hands(unit_id: String) -> void:
	if not _unit_data_by_id.has(unit_id):
		return
	var unit_data: UnitData = _unit_data_by_id[unit_id]
	if unit_data == null or unit_data.inventory == null:
		return
	var inv: Inventory = unit_data.inventory
	var left_id := inv.get_equipped_id(EquipmentDataClass.EquipType.LEFT_HAND)
	var right_id := inv.get_equipped_id(EquipmentDataClass.EquipType.RIGHT_HAND)
	if left_id.is_empty() and right_id.is_empty():
		_status_label.text = "%s 目前雙手都沒有裝備。" % unit_data.get_display_name()
		return
	inv.force_equip(right_id, EquipmentDataClass.EquipType.LEFT_HAND)
	inv.force_equip(left_id, EquipmentDataClass.EquipType.RIGHT_HAND)
	_status_label.text = "%s 已交換左右手裝備。" % unit_data.get_display_name()
	_refresh_all()

func _slot_name_for_type(equip_type: int) -> String:
	for slot_definition in SLOT_DEFINITIONS:
		if int(slot_definition.get("type", -1)) == equip_type:
			return String(slot_definition.get("label", "未知槽位"))
	return "未知槽位"

func _build_item_tooltip(eq: EquipmentData, slot_name: String) -> String:
	if eq == null:
		return "%s\n未知裝備" % slot_name
	var lines: PackedStringArray = []
	lines.append(eq.get_display_name())
	lines.append("槽位：%s" % slot_name)
	var desc := GameText.text(eq.description_key, "")
	if not desc.is_empty():
		lines.append(desc)
	var requirement_text := _format_requirements(eq)
	if requirement_text != "無":
		lines.append("需求：%s" % requirement_text)
	var bonus_text := _format_bonuses(eq)
	if not bonus_text.is_empty():
		lines.append("加成：%s" % bonus_text)
	return "\n".join(lines)

func _format_bonuses(eq: EquipmentData) -> String:
	var parts: PackedStringArray = []
	if eq.bonus_max_hp != 0:
		parts.append("HP %+d" % eq.bonus_max_hp)
	if eq.bonus_attack != 0:
		parts.append("ATK %+d" % eq.bonus_attack)
	if eq.bonus_defense != 0:
		parts.append("DEF %+d" % eq.bonus_defense)
	if eq.bonus_move_range != 0:
		parts.append("MOVE %+d" % eq.bonus_move_range)
	if eq.bonus_speed != 0:
		parts.append("SPD %+d" % eq.bonus_speed)
	if eq.bonus_str != 0:
		parts.append("STR %+d" % eq.bonus_str)
	if eq.bonus_dex != 0:
		parts.append("DEX %+d" % eq.bonus_dex)
	if eq.bonus_con != 0:
		parts.append("CON %+d" % eq.bonus_con)
	if eq.bonus_int != 0:
		parts.append("INT %+d" % eq.bonus_int)
	if eq.bonus_wis != 0:
		parts.append("WIS %+d" % eq.bonus_wis)
	if eq.bonus_cha != 0:
		parts.append("CHA %+d" % eq.bonus_cha)
	return ", ".join(parts)

func _get_equipped_id_by_type(inv: Inventory, equip_type: int) -> String:
	return inv.get_equipped_id(equip_type)

func _effective_attrs_without_slot(unit_data: UnitData, ignore_slot_type: int) -> Dictionary:
	var attrs := {
		"str": int(unit_data.str_stat),
		"dex": int(unit_data.dex_stat),
		"con": int(unit_data.con_stat),
		"int": int(unit_data.int_stat),
		"wis": int(unit_data.wis_stat),
		"cha": int(unit_data.cha_stat),
	}
	var inv: Inventory = unit_data.inventory
	if inv == null:
		return attrs

	var ignored_key := Inventory.get_slot_key(ignore_slot_type)
	var slot_map: Dictionary = inv.get_equipped_slot_map()
	for slot_key in slot_map.keys():
		if String(slot_key) == ignored_key:
			continue
		var equip_id := String(slot_map.get(slot_key, "")).strip_edges().to_lower()
		if equip_id.is_empty():
			continue
		var eq = EquipmentDataCsvLoader.find_equipment(equip_id)
		if eq == null:
			continue
		attrs["str"] = int(attrs["str"]) + int(eq.bonus_str)
		attrs["dex"] = int(attrs["dex"]) + int(eq.bonus_dex)
		attrs["con"] = int(attrs["con"]) + int(eq.bonus_con)
		attrs["int"] = int(attrs["int"]) + int(eq.bonus_int)
		attrs["wis"] = int(attrs["wis"]) + int(eq.bonus_wis)
		attrs["cha"] = int(attrs["cha"]) + int(eq.bonus_cha)

	return attrs

func _format_requirements(eq: EquipmentData) -> String:
	var parts: PackedStringArray = []
	if eq.req_str > 0:
		parts.append("STR %d" % eq.req_str)
	if eq.req_dex > 0:
		parts.append("DEX %d" % eq.req_dex)
	if eq.req_con > 0:
		parts.append("CON %d" % eq.req_con)
	if eq.req_int > 0:
		parts.append("INT %d" % eq.req_int)
	if eq.req_wis > 0:
		parts.append("WIS %d" % eq.req_wis)
	if eq.req_cha > 0:
		parts.append("CHA %d" % eq.req_cha)
	if parts.is_empty():
		return "無"
	return ", ".join(parts)

func _make_icon_for_type(equip_type: int, key: String) -> Texture2D:
	var bg := Color(0.16, 0.18, 0.22, 1.0)
	var fg := Color(0.94, 0.96, 1.0, 1.0)
	match equip_type:
		EquipmentDataClass.EquipType.HEAD:
			bg = Color(0.64, 0.55, 0.22, 1.0)
		EquipmentDataClass.EquipType.BODY:
			bg = Color(0.26, 0.48, 0.82, 1.0)
		EquipmentDataClass.EquipType.HANDS:
			bg = Color(0.64, 0.34, 0.22, 1.0)
		EquipmentDataClass.EquipType.FEET:
			bg = Color(0.23, 0.62, 0.35, 1.0)
		EquipmentDataClass.EquipType.LEFT_HAND:
			bg = Color(0.53, 0.28, 0.74, 1.0)
		EquipmentDataClass.EquipType.RIGHT_HAND:
			bg = Color(0.78, 0.24, 0.24, 1.0)
		EquipmentDataClass.EquipType.NECKLACE:
			bg = Color(0.18, 0.64, 0.68, 1.0)
		EquipmentDataClass.EquipType.RING_1:
			bg = Color(0.72, 0.56, 0.16, 1.0)
		EquipmentDataClass.EquipType.RING_2:
			bg = Color(0.52, 0.52, 0.6, 1.0)
		EquipmentDataClass.EquipType.CLOAK:
			bg = Color(0.2, 0.5, 0.64, 1.0)

	var image := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	image.fill_rect(Rect2i(1, 1, 30, 30), Color.WHITE)
	image.fill_rect(Rect2i(3, 3, 26, 26), bg)
	image.fill_rect(Rect2i(5, 5, 22, 22), bg.lightened(0.18))

	match equip_type:
		EquipmentDataClass.EquipType.HEAD:
			image.fill_rect(Rect2i(10, 9, 12, 8), fg)
			image.fill_rect(Rect2i(8, 17, 16, 5), fg)
		EquipmentDataClass.EquipType.BODY:
			image.fill_rect(Rect2i(9, 8, 14, 5), fg)
			image.fill_rect(Rect2i(11, 13, 10, 11), fg)
		EquipmentDataClass.EquipType.HANDS:
			image.fill_rect(Rect2i(8, 10, 6, 12), fg)
			image.fill_rect(Rect2i(18, 10, 6, 12), fg)
		EquipmentDataClass.EquipType.FEET:
			image.fill_rect(Rect2i(8, 18, 7, 6), fg)
			image.fill_rect(Rect2i(17, 18, 7, 6), fg)
		EquipmentDataClass.EquipType.LEFT_HAND:
			image.fill_rect(Rect2i(8, 8, 6, 16), fg)
			image.fill_rect(Rect2i(14, 12, 8, 8), fg)
		EquipmentDataClass.EquipType.RIGHT_HAND:
			image.fill_rect(Rect2i(15, 8, 6, 16), fg)
			image.fill_rect(Rect2i(10, 12, 8, 8), fg)
		EquipmentDataClass.EquipType.NECKLACE:
			image.fill_rect(Rect2i(11, 10, 10, 3), fg)
			image.fill_rect(Rect2i(13, 13, 6, 8), fg)
		EquipmentDataClass.EquipType.RING_1, EquipmentDataClass.EquipType.RING_2:
			image.fill_rect(Rect2i(10, 10, 12, 3), fg)
			image.fill_rect(Rect2i(10, 19, 12, 3), fg)
			image.fill_rect(Rect2i(10, 10, 3, 12), fg)
			image.fill_rect(Rect2i(19, 10, 3, 12), fg)
		EquipmentDataClass.EquipType.CLOAK:
			image.fill_rect(Rect2i(10, 8, 12, 4), fg)
			image.fill_rect(Rect2i(12, 12, 8, 12), fg)

	var marker := 6 + int(absf(float(hash(key) % 10)))
	image.fill_rect(Rect2i(marker, 25, 4, 2), Color(0.08, 0.1, 0.14, 1.0))
	return ImageTexture.create_from_image(image)

func _commit_bag_to_eventbus() -> void:
	if EventBus != null and EventBus.has_method("set_party_shared_bag_items"):
		EventBus.set_party_shared_bag_items(_bag_items)

func _close_overlay() -> void:
	ProjectSettings.set_setting("gui/timers/tooltip_delay_sec", _original_tooltip_delay)
	closed.emit()
	queue_free()
