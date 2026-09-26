## Independent screen-space art layer; replace the resource without changing battle logic.
extends CanvasLayer

@export var texture: Texture2D

func _ready() -> void:
	layer = -100
	var backdrop := TextureRect.new()
	backdrop.name = "BattleBackdropTexture"
	backdrop.texture = texture
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.modulate = Color(0.65, 0.70, 0.75)
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := ColorRect.new()
	veil.name = "AtmosphereVeil"
	veil.color = Color(0.055, 0.075, 0.09, 0.70)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
