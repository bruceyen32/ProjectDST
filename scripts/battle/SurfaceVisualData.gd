## SurfaceVisualData.gd — visual-only presentation for a gameplay surface_id.
## Keeping this separate from SurfaceData lets final art replace the prototype
## without changing movement, damage, reactions, or durations.
class_name SurfaceVisualData
extends Resource

@export var surface_id: String = "none"
@export var overlay_texture: Texture2D
@export var overlay_texture_path: String = ""
@export var overlay_modulate: Color = Color.WHITE
@export_range(60.0, 1024.0, 1.0) var world_size: float = 260.0
## Retains a minimum material read even where a transparent overlay has gaps.
@export_range(0.0, 1.0, 0.05) var base_tint_strength: float = 0.0

@export_group("Outer Edge")
@export var edge_color: Color = Color(1, 1, 1, 0)
@export_range(0.0, 4.0, 0.1) var edge_width: float = 0.0

@export_group("Loop Effect")
@export var effect_texture: Texture2D
@export var effect_texture_path: String = ""
@export_range(1, 16, 1) var effect_frames: int = 1
@export_range(0.0, 24.0, 0.5) var effect_fps: float = 0.0
@export_range(0.0, 1.0, 0.05) var effect_density: float = 0.0
@export_range(0.2, 2.5, 0.05) var effect_height_in_hexes: float = 1.0
@export var effect_modulate: Color = Color.WHITE


func resolve_textures_from_paths() -> void:
	if overlay_texture == null and not overlay_texture_path.is_empty():
		overlay_texture = load(overlay_texture_path) as Texture2D
	if effect_texture == null and not effect_texture_path.is_empty():
		effect_texture = load(effect_texture_path) as Texture2D
