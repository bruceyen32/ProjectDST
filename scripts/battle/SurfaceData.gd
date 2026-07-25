## SurfaceData.gd — 地表元素資料定義
## 描述地表對 AP、位移與狀態的影響

class_name SurfaceData
extends Resource

@export var surface_id: String = "none"
@export var display_name: String = "一般地面"
@export var description: String = ""

# 移動成本倍率：1.0 = 正常，2.0 = 走一格成本加倍
@export var move_cost_multiplier: float = 1.0

# 站在該格是否免疫推拉位移
@export var displacement_immune: bool = false

# 主動移動滑倒機率（0.0 ~ 1.0）
@export var slip_chance: float = 0.0

# 踩踏時即時傷害（0 = 無）
@export var step_damage: int = 0

# 踩踏時觸發麻痺機率（0.0 ~ 1.0）
@export var paralysis_chance: float = 0.0

# 是否阻擋遠程視線（例如蒸汽雲）
@export var blocks_line_of_sight: bool = false

# 顯示用標籤（例如 "潮濕"、"燃燒"）
@export var tags: PackedStringArray = PackedStringArray()

# 盤面渲染著色（與地板底色混合；無 overlay 貼圖時的 fallback）
@export var tint: Color = Color(0.0, 0.0, 0.0, 0.0)

# ── 視覺資源（可空；HexGrid 無圖時只用 tint）────────────────
@export_group("Visual")
@export var overlay_texture: Texture2D
@export var overlay_texture_path: String = ""
## 可選多幀（火／水等）；空則用 overlay_texture
@export var overlay_frames: Array[Texture2D] = []
@export var overlay_frame_paths: PackedStringArray = PackedStringArray()
@export var overlay_fps: float = 6.0
@export var edge_mask: Texture2D
@export var edge_mask_path: String = ""
## 可選粒子／特效場景路徑
@export var particle_scene_path: String = ""


func has_overlay_visual() -> bool:
	return overlay_texture != null or not overlay_frames.is_empty()


func resolve_textures_from_paths() -> void:
	if overlay_texture == null and overlay_texture_path != "":
		var t = load(overlay_texture_path)
		if t is Texture2D:
			overlay_texture = t
	if overlay_frames.is_empty() and not overlay_frame_paths.is_empty():
		for path in overlay_frame_paths:
			var p := String(path).strip_edges()
			if p == "":
				continue
			var frame = load(p)
			if frame is Texture2D:
				overlay_frames.append(frame)
	if edge_mask == null and edge_mask_path != "":
		var m = load(edge_mask_path)
		if m is Texture2D:
			edge_mask = m
