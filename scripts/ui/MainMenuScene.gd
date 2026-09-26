extends Control
## Main menu: warm adventure, stitched worlds, and a little uncertainty.

const TEST_LEVEL_MENU_SCENE := "res://scenes/ui/TestLevelSelectScene.tscn"
const ROGUELITE_MODE_SCENE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"
const GOLD := Color("d6bd85")
const IVORY := Color("eee5d3")
const MUTED := Color("bcc9b3")
const DESIGN_SIZE := Vector2(1600, 900)

@onready var RogueliteRun: Node = get_node("/root/RogueliteRun")
var _canvas: Control
var _serif: SystemFont
var _sans: SystemFont
var _status: Label

func _ready() -> void:
	_serif = SystemFont.new()
	_serif.font_names = PackedStringArray(["Noto Serif CJK TC", "Source Han Serif TC", "PMingLiU", "MingLiU", "serif"])
	_sans = SystemFont.new()
	_sans.font_names = PackedStringArray(["Noto Sans CJK TC", "Microsoft JhengHei", "sans-serif"])
	_build_ui()
	resized.connect(_fit_layout)
	_fit_layout()
	_canvas.modulate.a = 0.0
	create_tween().tween_property(_canvas, "modulate:a", 1.0, 0.8)

func _copy(zh: String, en: String) -> String:
	return zh if TranslationServer.get_locale().begins_with("zh") else en

func _build_ui() -> void:
	var background := TextureRect.new()
	background.texture = load("res://assets/ui/main_menu/stitched_worlds.png")
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	# Keep typography readable independently of the illustration crop.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.43, 1.0])
	gradient.colors = PackedColorArray([Color(0.045, 0.075, 0.045, 0.92), Color(0.045, 0.075, 0.045, 0.53), Color(0.045, 0.075, 0.045, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2.RIGHT
	var scrim := TextureRect.new()
	scrim.texture = texture
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	var bottom_gradient := Gradient.new()
	bottom_gradient.offsets = PackedFloat32Array([0.0, 0.7, 1.0])
	bottom_gradient.colors = PackedColorArray([Color(0.01, 0.025, 0.03, 0.0), Color(0.01, 0.025, 0.03, 0.0), Color(0.01, 0.025, 0.03, 0.85)])
	var bottom_texture := GradientTexture2D.new()
	bottom_texture.gradient = bottom_gradient
	bottom_texture.fill_from = Vector2.ZERO
	bottom_texture.fill_to = Vector2.DOWN
	var bottom_shade := TextureRect.new()
	bottom_shade.texture = bottom_texture
	bottom_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom_shade)
	_canvas = Control.new()
	_canvas.size = DESIGN_SIZE
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	var ornament := Control.new()
	ornament.set_script(load("res://scripts/ui/MainMenuAtmosphere.gd"))
	ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(ornament)
	_label("P R O J E C T   D S T", Vector2(76, 43), 15, GOLD)
	_label("T A C T I C A L   R O G U E L I T E", Vector2(1160, 43), 12, Color("243c31"), Vector2(365, 28), HORIZONTAL_ALIGNMENT_RIGHT)
	_label("Project DST", Vector2(94, 200), 72, IVORY, Vector2(620, 104), HORIZONTAL_ALIGNMENT_LEFT, true)
	_label("W O R L D S   W O R T H   F I N D I N G", Vector2(101, 309), 14, GOLD)
	_label(_copy("下一個世界，和你們一起。", "Another world. The same companions."), Vector2(101, 384), 21, IVORY)
	_label(_copy("循著失蹤商隊的痕跡，走進層層未知。", "Follow the lost caravan into worlds unknown."), Vector2(101, 424), 16, MUTED)
	var start := _button("StartExpedition", _copy("進入塔底", "Enter the lower hall"), _copy("與同伴歇腳  /  整備下一段旅程", "REST WITH YOUR PARTY  /  PREPARE TO EXPLORE"), Vector2(100, 517), true, _open_roguelite_mode)
	var testing := _button("TestLevels", _copy("試煉場", "Proving grounds"), _copy("開發測試關卡", "DEVELOPER TEST LEVELS"), Vector2(100, 617), false, _open_test_levels)
	var leave := Button.new()
	leave.name = "QuitGame"
	leave.text = _copy("離開遊戲", "Exit game")
	leave.position = Vector2(100, 724)
	leave.size = Vector2(145, 40)
	leave.alignment = HORIZONTAL_ALIGNMENT_LEFT
	leave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	leave.add_theme_font_override("font", _sans)
	leave.add_theme_font_size_override("font_size", 16)
	leave.add_theme_color_override("font_color", MUTED)
	leave.add_theme_color_override("font_hover_color", IVORY)
	leave.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	leave.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	leave.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	leave.add_theme_stylebox_override("focus", _style(Color(0, 0, 0, 0), GOLD))
	leave.pressed.connect(func() -> void: get_tree().quit())
	_canvas.add_child(leave)
	start.focus_neighbor_bottom = testing.get_path()
	testing.focus_neighbor_top = start.get_path()
	testing.focus_neighbor_bottom = leave.get_path()
	leave.focus_neighbor_top = testing.get_path()
	start.grab_focus()
	_label(_copy("縫界塔", "THE STITCHED TOWER"), Vector2(1190, 753), 17, IVORY, Vector2(310, 30), HORIZONTAL_ALIGNMENT_RIGHT, true)
	_label(_copy("層域奇觀 · 戰術抉擇 · 遠征群像", "WORLDS · TACTICS · COMPANIONS"), Vector2(1140, 786), 12, MUTED, Vector2(360, 26), HORIZONTAL_ALIGNMENT_RIGHT)
	_label(_copy("↑ ↓  選擇     ENTER  確認", "↑ ↓  SELECT     ENTER  CONFIRM"), Vector2(76, 845), 12, MUTED)
	_label("D E V E L O P M E N T   B U I L D   /   0 2", Vector2(1120, 845), 11, GOLD, Vector2(404, 24), HORIZONTAL_ALIGNMENT_RIGHT)
	_status = _label("", Vector2(270, 728), 14, IVORY, Vector2(650, 54))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _fit_layout() -> void:
	var ratio := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_canvas.scale = Vector2.ONE * ratio
	_canvas.position = (size - DESIGN_SIZE * ratio) * 0.5

func _label(value: String, at: Vector2, font_size: int, color: Color, dimensions := Vector2(700, 34), alignment := HORIZONTAL_ALIGNMENT_LEFT, serif := false) -> Label:
	var label := Label.new()
	label.text = value
	label.position = at
	label.size = dimensions
	label.horizontal_alignment = alignment
	label.add_theme_font_override("font", _serif if serif else _sans)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(label)
	return label

func _style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_border_width_all(1)
	style.border_color = border
	style.content_margin_left = 22
	style.content_margin_right = 22
	return style

func _button(node_name: String, title: String, subtitle: String, at: Vector2, primary: bool, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.position = at
	button.size = Vector2(448, 82)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.accessibility_name = title
	button.accessibility_description = subtitle
	var fill := Color("665337") if primary else Color(0.035, 0.066, 0.073, 0.8)
	button.add_theme_stylebox_override("normal", _style(fill, Color("a18b62") if primary else Color("465752")))
	button.add_theme_stylebox_override("hover", _style(Color("806a46") if primary else Color("233a3a"), GOLD))
	button.add_theme_stylebox_override("pressed", _style(Color("443b2b"), IVORY))
	var focus := _style(Color(0, 0, 0, 0), IVORY)
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(action)
	_canvas.add_child(button)
	var heading := _label(title, Vector2(25, 10), 24, IVORY, Vector2(350, 34), HORIZONTAL_ALIGNMENT_LEFT, true)
	heading.reparent(button, false)
	var description := _label(subtitle, Vector2(26, 49), 11, Color("d6c8ae") if primary else MUTED, Vector2(360, 23))
	description.reparent(button, false)
	var arrow := _label("›", Vector2(402, 20), 32, GOLD, Vector2(26, 40))
	arrow.reparent(button, false)
	return button

func _open_test_levels() -> void:
	_change_scene(TEST_LEVEL_MENU_SCENE)

func _open_roguelite_mode() -> void:
	if RogueliteRun != null and RogueliteRun.has_method("prepare_menu_entry"):
		RogueliteRun.prepare_menu_entry()
	_change_scene(ROGUELITE_MODE_SCENE)

func _change_scene(path: String) -> void:
	var error := get_tree().change_scene_to_file(path)
	if error != OK:
		_status.text = _copy("無法開啟場景，請稍後再試。", "Unable to open scene. Please try again.")
		push_error("Failed to change scene to %s (error %d)" % [path, error])
