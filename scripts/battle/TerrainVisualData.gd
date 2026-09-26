## TerrainVisualData.gd — 底層地形視覺（對應 terrain_variant）
## 與 LevelTileData 邏輯分離；無貼圖時 HexGrid 使用程式色塊 fallback。

class_name TerrainVisualData
extends Resource

@export var terrain_id: String = "plains"

@export_group("Top Face")
## 頂面變體（執行期可依 cell hash 挑選）
@export var top_textures: Array[Texture2D] = []
@export var top_texture_paths: PackedStringArray = PackedStringArray()
@export var modulate: Color = Color.WHITE
@export var use_checker_tint: bool = true
@export_group("Sparse Decoration")
@export var decoration_texture: Texture2D
@export_range(0.0, 1.0) var decoration_density: float = 0.22

@export_group("Elevation Edges")
@export var edge_texture: Texture2D
@export var edge_texture_path: String = ""
## 無 edge 貼圖時崖壁著色
@export var edge_color_fallback: Color = Color(0, 0, 0, 0)

@export_group("Obstacle / Block")
@export var obstacle_top: Texture2D
@export var obstacle_side: Texture2D
@export var obstacle_top_path: String = ""
@export var obstacle_side_path: String = ""

@export_group("Ramp")
@export var ramp_texture: Texture2D
@export var ramp_texture_path: String = ""

## 邏輯色 fallback（對齊 HexGrid._get_base_terrain_color）
@export_group("Fallback")
@export var fallback_color: Color = Color(0.22, 0.31, 0.20, 1.0)


func has_top_texture() -> bool:
	return not top_textures.is_empty()


func pick_top_texture(cell: Vector2i = Vector2i.ZERO) -> Texture2D:
	if top_textures.is_empty():
		return null
	if top_textures.size() == 1:
		return top_textures[0]
	var idx: int = absi(cell.x * 73856093 + cell.y * 19349663) % top_textures.size()
	return top_textures[idx]


func resolve_textures_from_paths() -> void:
	if top_textures.is_empty() and not top_texture_paths.is_empty():
		for path in top_texture_paths:
			var p := String(path).strip_edges()
			if p == "":
				continue
			var tex = load(p)
			if tex is Texture2D:
				top_textures.append(tex)
	if edge_texture == null and edge_texture_path != "":
		var e = load(edge_texture_path)
		if e is Texture2D:
			edge_texture = e
	if obstacle_top == null and obstacle_top_path != "":
		var ot = load(obstacle_top_path)
		if ot is Texture2D:
			obstacle_top = ot
	if obstacle_side == null and obstacle_side_path != "":
		var os = load(obstacle_side_path)
		if os is Texture2D:
			obstacle_side = os
	if ramp_texture == null and ramp_texture_path != "":
		var r = load(ramp_texture_path)
		if r is Texture2D:
			ramp_texture = r
