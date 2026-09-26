## Lightweight shared-sheet animation for sparse surface effects.
extends Sprite2D

var animation_fps: float = 8.0
var phase_seconds: float = 0.0
var _elapsed: float = 0.0


func _ready() -> void:
	_elapsed = phase_seconds
	_update_frame()


func _process(delta: float) -> void:
	if hframes <= 1 or animation_fps <= 0.0:
		return
	_elapsed += delta
	_update_frame()


func _update_frame() -> void:
	frame = posmod(int(floor(_elapsed * animation_fps)), maxi(1, hframes))

