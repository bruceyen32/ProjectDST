## PropVisualData.gd — 地圖裝飾物視覺（tree / rock / building）
## 對應 LevelObjectData.object_type + variant。

class_name PropVisualData
extends Resource

@export var prop_id: String = ""
## 與 LevelObjectData.ObjectType 對齊：tree / rock / building
@export var object_type: String = "tree"
@export var variant: int = 0

@export_group("Sprite")
@export var texture: Texture2D
@export var texture_path: String = ""
@export var offset: Vector2 = Vector2(0, -8)
@export var y_sort_offset: float = 0.0

@export_group("Gameplay Hints")
## 軟／硬視線提示（實際 LoS 仍以地形規則為主，此為擴充）
@export var blocks_los: bool = false
@export var footprint_radius: int = 0


func has_texture() -> bool:
	return texture != null


func resolve_textures_from_paths() -> void:
	if texture == null and texture_path != "":
		var t = load(texture_path)
		if t is Texture2D:
			texture = t
