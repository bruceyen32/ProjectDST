extends SceneTree

class MemoryRun extends "res://scripts/roguelite/RogueliteRun.gd":
	func _load_persistent_state() -> void:
		_persistent_state = {}
	func _save_persistent_state() -> void:
		pass
	func clear_run_checkpoint() -> void:
		pass
	func save_run_checkpoint() -> Dictionary:
		return {"ok": true}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1600, 900)
	var original := root.get_node("RogueliteRun")
	root.remove_child(original)
	original.free()
	var run := MemoryRun.new()
	run.name = "RogueliteRun"
	root.add_child(run)
	run.start_new_run()
	var art = load("res://scripts/roguelite/RogueliteRouteArt.gd")
	for index in range(5):
		var texture: AtlasTexture = art.back_illustration(index)
		assert(Rect2(Vector2.ZERO, texture.atlas.get_size()).encloses(texture.region))
	var scene: PackedScene = load("res://scenes/roguelite/RogueliteTowerScene.tscn")
	var tower := scene.instantiate()
	root.add_child(tower)
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(root.get_texture().get_image().save_png("res://docs/design/party-door-backs-preview.png") == OK)
	tower.queue_free()
	await process_frame
	print("PARTY_SCENE_ART_PASS: four protagonist backs, fallback atlas bounds, tower render")
	quit()
