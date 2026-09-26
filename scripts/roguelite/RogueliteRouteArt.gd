extends RefCounted

const FIGURES = preload("res://assets/ui/tower_route/figures_portal.png")
const BACK_ILLUSTRATIONS = preload("res://assets/ui/tower_route/party_back_illustrations.png")
const PROTAGONIST_BACKS = preload("res://assets/ui/tower_route/party_back_protagonists_v1.png")
const ICONS = preload("res://assets/ui/tower_route/icons.png")
const PAPER = preload("res://assets/ui/tower_route/parchment.png")
const VOID = preload("res://assets/ui/tower_route/void.png")

static func region(texture: Texture2D, index: int, count: int, top: float, height: float) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	var width := float(texture.get_width()) / count
	atlas.region = Rect2(index * width, top, width, height)
	atlas.filter_clip = true
	return atlas

static func figure(index: int) -> AtlasTexture:
	# Cell boundaries include the staffs and the portal's soft outer edge.
	var boundaries := [0.0, 380.0, 735.0, 1090.0, 1445.0, 1800.0, 2172.0]
	var atlas := AtlasTexture.new()
	atlas.atlas = FIGURES
	atlas.region = Rect2(boundaries[index], 0, boundaries[index + 1] - boundaries[index], 700)
	atlas.filter_clip = true
	return atlas

static func icon(node_type: String) -> AtlasTexture:
	return region(ICONS, int({"battle": 0, "elite": 1, "supply": 2, "event": 3, "boss": 4}.get(node_type, 0)), 5, 100, 520)

static func back_illustration(index: int) -> AtlasTexture:
	if index >= 0 and index < 4:
		var cuts := [0.0, 496.0, 926.0, 1361.0, 1774.0]
		var hero := AtlasTexture.new()
		hero.atlas = PROTAGONIST_BACKS
		hero.region = Rect2(cuts[index], 0, cuts[index + 1] - cuts[index], PROTAGONIST_BACKS.get_height())
		hero.filter_clip = true
		return hero
	var boundaries := [0.0, 450.0, 850.0, 1180.0, 1560.0, 1962.0]
	var atlas := AtlasTexture.new()
	atlas.atlas = BACK_ILLUSTRATIONS
	atlas.region = Rect2(boundaries[index], 0, boundaries[index + 1] - boundaries[index], BACK_ILLUSTRATIONS.get_height())
	atlas.filter_clip = true
	return atlas

static func image(texture: Texture2D, parent: Node) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

static func tint(rect: TextureRect, color: Color) -> void:
	var shader := Shader.new()
	shader.code = "shader_type canvas_item; uniform vec4 ink : source_color; varying vec4 vertex_tint; void vertex(){ vertex_tint = COLOR; } void fragment(){ COLOR = vec4(ink.rgb, texture(TEXTURE, UV).a * ink.a) * vertex_tint; }"
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("ink", color)
	rect.material = material
