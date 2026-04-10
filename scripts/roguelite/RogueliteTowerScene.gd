extends Control

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")

const NodeCardScene = preload("res://scenes/roguelite/RogueliteNodeCard.tscn")
const PartyStatusOverlayScene = preload("res://scenes/roguelite/RoguelitePartyStatusOverlay.tscn")

@onready var _title_label: Label = %TitleLabel
@onready var _status_label: Label = %StatusLabel
@onready var _map_canvas: Control = %MapCanvas
@onready var _node_layer: Control = %NodeLayer
@onready var _detail_title_label: Label = %DetailTitleLabel
@onready var _detail_desc_label: Label = %DetailDescLabel
@onready var _enter_button: Button = %EnterButton
@onready var _back_button: Button = %BackButton
@onready var _party_status_button: Button = %PartyStatusButton

var _node_positions: Dictionary = {}
var _active_party_status_overlay: RoguelitePartyStatusOverlay = null

func _ready() -> void:
	_title_label.text = GameText.text("roguelite.tower.title", "Tower Route")
	_enter_button.text = GameText.text("roguelite.tower.enter", "Enter Node")
	_back_button.text = GameText.text("roguelite.tower.back_town", "Return to Town")
	_party_status_button.text = GameText.text("roguelite.tower.party_status", "Party Status")
	_enter_button.pressed.connect(_on_enter_pressed)
	_back_button.pressed.connect(_on_back_pressed)
	_party_status_button.pressed.connect(_on_party_status_pressed)
	_refresh()

func _refresh() -> void:
	_status_label.text = "%s: %d  |  %s" % [
		GameText.text("roguelite.town.supplies", "Supplies"),
		RogueliteRun.get_supplies(),
		GameText.text("roguelite.tower.status_hint", "Choose one branch and commit to it."),
	]
	_back_button.disabled = true
	_back_button.tooltip_text = GameText.text("roguelite.tower.back_town_locked", "Cannot return to town after tower push starts.")
	for child in _node_layer.get_children():
		child.queue_free()
	_node_positions.clear()
	for node in RogueliteRun.get_tower_nodes():
		var card = NodeCardScene.instantiate()
		card.position = Vector2(60 + int(node.get("x", 0)) * 220, 60 + int(node.get("y", 0)) * 150)
		card.node_selected.connect(_on_node_selected)
		_node_layer.add_child(card)
		card.bind(node)
		_node_positions[String(node.get("id", ""))] = _map_canvas.position + card.position + Vector2(90, 52)
	_update_detail_panel(RogueliteRun.get_selected_tower_node())
	queue_redraw()

func _on_node_selected(node_id: String) -> void:
	RogueliteRun.select_tower_node(node_id)
	_update_detail_panel(RogueliteRun.get_selected_tower_node())

func _update_detail_panel(node: Dictionary) -> void:
	if node.is_empty():
		_detail_title_label.text = GameText.text("roguelite.tower.no_selection", "No node selected")
		_detail_desc_label.text = GameText.text("roguelite.tower.no_selection_desc", "Pick an available node from the route map.")
		_enter_button.disabled = true
		return
	_detail_title_label.text = String(node.get("title", ""))
	_detail_desc_label.text = String(node.get("description", ""))
	_enter_button.disabled = false

func _draw() -> void:
	for edge in RogueliteRun.get_tower_edges():
		var from_id := String(edge.get("from", ""))
		var to_id := String(edge.get("to", ""))
		if not _node_positions.has(from_id) or not _node_positions.has(to_id):
			continue
		draw_line(_node_positions[from_id], _node_positions[to_id], Color(0.6, 0.66, 0.74, 0.85), 3.0)

func _on_enter_pressed() -> void:
	var result: Dictionary = RogueliteRun.enter_selected_node()
	if not bool(result.get("ok", false)):
		_status_label.text = String(result.get("message", ""))
		return
	var scene_path := String(result.get("scene", "")).strip_edges()
	if scene_path == "":
		_refresh()
		return
	var error := get_tree().change_scene_to_file(scene_path)
	if error != OK:
		push_error("Failed to change scene to %s (error %d)" % [scene_path, error])

func _on_back_pressed() -> void:
	_status_label.text = GameText.text("roguelite.tower.back_town_locked", "Cannot return to town after tower push starts.")

func _on_party_status_pressed() -> void:
	if _active_party_status_overlay != null and is_instance_valid(_active_party_status_overlay):
		return
	_active_party_status_overlay = PartyStatusOverlayScene.instantiate()
	add_child(_active_party_status_overlay)
	_active_party_status_overlay.open_with_run(RogueliteRun)
	_active_party_status_overlay.closed.connect(func() -> void:
		_active_party_status_overlay = null
		_refresh()
	)
