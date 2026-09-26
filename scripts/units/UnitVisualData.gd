## UnitVisualData.gd — 單位戰場／UI 視覺資源（與 UnitData 邏輯分離）
## 由 unit_visual_catalog.csv 載入；貼圖可為空，執行期 fallback 膠囊／色塊。

class_name UnitVisualData
extends Resource

enum FacingMode {
	SIX_DIR,           # 完整六向（對應 HexGrid.DIRS）
	THREE_DIR_FLIP,    # 三向 + flip_h 湊六向
	FLIP_X_ONLY,       # 單向或雙向，僅水平翻轉
}

# ── 識別 ──────────────────────────────────────────────────────
@export var visual_id: String = ""

# ── 戰場 ──────────────────────────────────────────────────────
@export_group("Battle")
## 可選 SpriteFrames（優先於單張 texture）
@export var battle_sprite_frames: SpriteFrames
## 無 SpriteFrames 時的靜態圖或 spritesheet
@export var battle_texture: Texture2D
## spritesheet 橫向幀數（>0 時 battle_texture 視為網格 spritesheet）
@export var battle_spritesheet_hframes: int = 0
## spritesheet 縱向幀數（預設 1 = 單行水平排列）
@export var battle_spritesheet_vframes: int = 1
@export var facing_mode: FacingMode = FacingMode.SIX_DIR
## 腳底對齊微調（預設接近舊 Sprite2D offset）
@export var sprite_offset: Vector2 = Vector2(0, -16)
## sprite 整體縮放（1.0 = 原始大小；hex_size=20 建議 0.45–0.55）
@export var sprite_scale: Vector2 = Vector2(1.0, 1.0)
## 逐幀額外偏移修正（六向，對應 DIRS[0..5]；空陣列 = 不修正）
@export var frame_offsets: Array[Vector2] = []
## 方向行索引映射（六向 DIRS[0..5] → spritesheet row；空 = 恆等對應）
## 例：8dir 底圖用 "1,2,3,5,6,7"（跳過 E[0],W[4]，取 SE/S/SW/NW/N/NE）
@export var dir_row_indices: PackedInt32Array = PackedInt32Array()
## 用於血條／名字／狀態圖示垂直排版
@export var body_height_px: float = 36.0
@export var shadow_offset: Vector2 = Vector2(0, 0)
## 像素角色使用 nearest；手繪角色維持 linear。
@export var battle_texture_filter: CanvasItem.TextureFilter = CanvasItem.TEXTURE_FILTER_LINEAR

# ── UI ────────────────────────────────────────────────────────
@export_group("UI")
@export var portrait: Texture2D
@export var dialogue_portrait: Texture2D
@export var ui_icon: Texture2D

# ── 可選路徑（CSV 填路徑、Loader 再 load；編輯器也可直接指 Texture）──
@export_group("Path Overrides")
@export var battle_texture_path: String = ""
@export var battle_sprite_frames_path: String = ""
@export var portrait_path: String = ""
@export var dialogue_portrait_path: String = ""
@export var ui_icon_path: String = ""

func has_battle_visual() -> bool:
	return battle_sprite_frames != null or battle_texture != null


## frame_idx 對應平頂六角格的螢幕方向：0=SE, 1=S, 2=SW, 3=NW, 4=N, 5=NE
func get_frame_offset(frame_idx: int) -> Vector2:
	if frame_offsets.is_empty() or frame_idx < 0 or frame_idx >= frame_offsets.size():
		return Vector2.ZERO
	return frame_offsets[frame_idx] as Vector2


## 將 DIRS 索引 (0–5) 映射到 spritesheet 實際行號
func get_dir_row_index(dir_idx: int) -> int:
	if dir_row_indices.is_empty() or dir_idx < 0 or dir_idx >= dir_row_indices.size():
		return dir_idx
	return int(dir_row_indices[dir_idx])


## 從六向索引取得 spritesheet 幀的 region rect
## frame_idx 對應平頂六角格的螢幕方向：0=SE, 1=S, 2=SW, 3=NW, 4=N, 5=NE
## 網格排列：左→右、上→下，frame_idx 0 為左上角
func get_frame_rect(frame_idx: int) -> Rect2:
	if battle_texture == null or battle_spritesheet_hframes <= 0:
		return Rect2(0, 0, 0, 0)
	var hf: int = battle_spritesheet_hframes
	var vf: int = maxi(1, battle_spritesheet_vframes)
	var fw: float = battle_texture.get_width() / float(hf)
	var fh: float = battle_texture.get_height() / float(vf)
	var col: int = frame_idx % hf
	var row: int = frame_idx / hf
	return Rect2(float(col) * fw, float(row) * fh, fw, fh)


func resolve_textures_from_paths() -> void:
	if battle_sprite_frames == null and battle_sprite_frames_path != "":
		var frames = load(battle_sprite_frames_path)
		if frames is SpriteFrames:
			battle_sprite_frames = frames
	if battle_texture == null and battle_texture_path != "":
		var tex = load(battle_texture_path)
		if tex is Texture2D:
			battle_texture = tex
	if portrait == null and portrait_path != "":
		var p = load(portrait_path)
		if p is Texture2D:
			portrait = p
	if dialogue_portrait == null and dialogue_portrait_path != "":
		var d = load(dialogue_portrait_path)
		if d is Texture2D:
			dialogue_portrait = d
	if ui_icon == null and ui_icon_path != "":
		var ic = load(ui_icon_path)
		if ic is Texture2D:
			ui_icon = ic
