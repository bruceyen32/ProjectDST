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
## 無 SpriteFrames 時的靜態圖或 sheet
@export var battle_texture: Texture2D
@export var facing_mode: FacingMode = FacingMode.SIX_DIR
## 腳底對齊微調（預設接近舊 Sprite2D offset）
@export var sprite_offset: Vector2 = Vector2(0, -16)
## 用於血條／名字／狀態圖示垂直排版
@export var body_height_px: float = 36.0
@export var shadow_offset: Vector2 = Vector2(0, 0)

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
