extends SceneTree
## Uses real run logic with disk persistence disabled. Optional -- --capture writes previews.

class MemoryRun extends "res://scripts/roguelite/RogueliteRun.gd":
	func _load_persistent_state() -> void:
		_persistent_state = {}
	func _save_persistent_state() -> void:
		pass
	func clear_run_checkpoint() -> void:
		pass
	func save_run_checkpoint() -> Dictionary:
		return {"ok": true}

const BASE := "res://scenes/roguelite/RogueliteMagicalSpaceScene.tscn"
const MENU := "res://scenes/ui/MainMenuScene.tscn"

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error("TOWER_BASE_FAIL: " + message)
		quit(1)
		assert(condition, message)

func _capture(filename: String) -> void:
	if not OS.get_cmdline_user_args().has("--capture"):
		return
	await create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png("res://docs/design/" + filename + ".png")
	_check(error == OK, "save preview " + filename)

func _run() -> void:
	TranslationServer.set_locale("zh_TW")
	root.size = Vector2i(1600, 900)
	var original := root.get_node("RogueliteRun")
	root.remove_child(original)
	original.free()
	var run := MemoryRun.new()
	run.name = "RogueliteRun"
	root.add_child(run)
	# This test covers free exploration; ChapterOneStorySmokeTest covers intros.
	run.record_seen_dialogue("story.ch01.opening", "profile")
	run.record_seen_dialogue("story.ch01.first_departure", "profile")
	await process_frame
	_check(change_scene_to_file(MENU) == OK, "menu loads")
	await create_timer(1.0).timeout
	await _capture("main-menu-preview")
	current_scene.find_child("StartExpedition", true, false).pressed.emit()
	await process_frame
	await process_frame
	var base := current_scene
	_check(base is Control, "tower base is an illustrated tactical-view Control")
	var departure_text_keys: Array[String] = []
	departure_text_keys.append_array([
		"roguelite.space.main_menu", "roguelite.space.prepare_party", "roguelite.space.party_relics",
		"roguelite.space.ascend_button", "roguelite.space.core_ready_format", "roguelite.space.starting_skills.required",
		"roguelite.space.preparation.title", "roguelite.space.preparation.hint", "roguelite.space.done",
		"roguelite.space.debug.unlock_shaman", "roguelite.space.debug.build_proof", "roguelite.space.companion_format",
		"roguelite.space.choose_core_format", "roguelite.space.scene_load_failed",
	])
	for field in ["eyebrow_key", "title_key", "subtitle_key", "welcome_key"]:
		departure_text_keys.append(String(base._data.get(field, "")))
	for resident in base._residents:
		for field in ["name_key", "place_key", "description_key", "line_key"]:
			departure_text_keys.append(String(resident.get(field, "")))
	for locale in ["zh_TW", "en"]:
		TranslationServer.set_locale(locale)
		GameText.reload()
		for key in departure_text_keys:
			_check(not key.is_empty() and GameText.text(key) != key, "departure text key resolves in %s: %s" % [locale, key])
	TranslationServer.set_locale("zh_TW")
	GameText.reload()
	for old_node in ["IsoGrid", "GridInputHandler", "Camera2D", "UnitsLayer"]:
		_check(base.find_child(old_node, true, false) == null, "removed world node " + old_node)
	_check(base.find_child("Resident_shaman", true, false) == null, "locked resident is hidden")
	_check(base.find_child("Residents", true, false).get_child_count() == 5, "four initial companions and wizard")
	_check(base.find_child("ResidentCard", true, false) == null, "legacy resident vignette card was removed")
	_check(base.find_child("ResidentDialogue", true, false) != null, "residents share the dialogue portrait presenter")
	var eir := base.find_child("Resident_eir", true, false) as Button
	var eir_data: Dictionary = {}
	for resident in base._residents:
		if String(resident.get("id", "")) == "eir":
			eir_data = resident
			break
	_check(not eir_data.is_empty(), "Eir resident data exists")
	var resting_position := eir.position
	eir.pressed.emit()
	_check(base._selected_resident == "eir", "clicking a character opens their dialogue")
	_check(base._resident_dialogue.is_playing(), "resident dialogue uses the shared dialogue panel")
	_check(not base._resident_dialogue._speaker_label.visible and base._resident_dialogue._speaker_label.text.is_empty(), "narration hides the speaker field")
	_check(base._resident_dialogue._body_label.text == base._text(eir_data.get("description_key", "")), "narration contains only the resident description")
	_check(not base._resident_dialogue.debug_portrait_slot("left").visible, "narration does not show a character portrait")
	await _capture("tower-base-resident-narration-preview")
	base._resident_dialogue._next()
	var resident_portrait: Dictionary = base._resident_dialogue.debug_portrait_slot("left")
	_check(resident_portrait.visible and resident_portrait.unit_id == "player_warrior", "next line shows the matching resident portrait")
	_check(base._resident_dialogue._speaker_label.text == base._text(eir_data.get("name_key", "")), "character line uses the resident name")
	_check(base._resident_dialogue._body_label.text == base._text(eir_data.get("line_key", "")), "character line excludes narration")
	await _capture("tower-base-resident-dialogue-preview")
	root.get_node("EventBus").camp_world_clicked.emit(Vector2(500, 450), Vector2i(5, 5))
	await process_frame
	_check(eir.position == resting_position, "world click cannot move a resident")
	base._show_resident("")
	await _capture("tower-base-preview")
	base.find_child("PrepareParty", true, false).pressed.emit()
	_check(base._modal.visible, "preparation opens")
	_check(eir.focus_mode == Control.FOCUS_NONE, "modal excludes room keyboard focus")
	await _capture("tower-base-preparation")
	var picker := base.find_child("player_warrior_Core0", true, false) as OptionButton
	var old_slots: Array[String] = run.get_party_skill_slots("player_warrior")
	var alternate := -1
	for index in range(1, picker.item_count):
		if String(picker.get_item_metadata(index)) != old_slots[0]:
			alternate = index
			break
	_check(alternate > 0, "third core can replace a starting skill")
	picker.select(alternate)
	picker.item_selected.emit(alternate)
	var new_slots: Array[String] = run.get_party_skill_slots("player_warrior")
	_check(new_slots[0] != old_slots[0] and new_slots[1] == old_slots[1], "skill picker updates real run state")
	_check(new_slots[0] != new_slots[1], "starting cores remain distinct")
	base._on_unlock_shaman_pressed()
	_check(base.find_child("Resident_shaman", true, false) == null, "unpainted unlocked reserve stays in preparation UI")
	var party_picker := base.find_child("PartySlot0", true, false) as OptionButton
	var shaman_index := -1
	for index in range(party_picker.item_count):
		if String(party_picker.get_item_metadata(index)) == "shaman":
			shaman_index = index
	_check(shaman_index >= 0, "unlocked shaman available to select")
	party_picker.select(shaman_index)
	party_picker.item_selected.emit(shaman_index)
	_check(run.get_party_unit_ids().has("player_shaman"), "party composition updates")
	_check(not run.get_party_unit_ids().has("player_warrior"), "warrior moved out of departure party")
	_check(base.find_child("Resident_eir", true, false) != null, "reserve warrior stays in the room")
	_check(base.find_child("Residents", true, false).get_child_count() == 5, "painted room hotspots remain stable after roster changes")
	base._close_preparation()
	_check(not base._modal.visible, "preparation closes")
	_check(base.find_child("Resident_eir", true, false).focus_mode == Control.FOCUS_ALL, "room keyboard focus restored")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	var depart := base.find_child("DepartTower", true, false) as Button
	_check(depart.get_global_rect().end.x <= base.size.x and depart.get_global_rect().end.y <= base.size.y, "departure remains inside logical viewport")
	await _capture("tower-base-1280")
	root.size = Vector2i(1024, 768)
	await process_frame
	await process_frame
	_check(depart.get_global_rect().end.x <= base.size.x and depart.get_global_rect().end.y <= base.size.y, "4:3 viewport preserves whole room")
	await _capture("tower-base-4x3")
	root.size = Vector2i(1600, 900)
	await process_frame
	base._on_open_party_loadout_pressed()
	await process_frame
	_check(is_instance_valid(base._overlay), "relic overlay opens")
	base._overlay._on_close_pressed()
	await process_frame
	_check(run.can_depart_town(), "assembled party can depart")
	depart.pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene.scene_file_path == "res://scenes/roguelite/RogueliteTowerScene.tscn", "departure enters tower")
	_check(change_scene_to_file(BASE) == OK, "existing return path loads new tower base")
	await process_frame
	await process_frame
	_check(current_scene.find_child("Resident_eir", true, false) != null, "reserve survives return to base")
	current_scene.find_child("ReturnMenu", true, false).pressed.emit()
	await process_frame
	await process_frame
	_check(current_scene.scene_file_path == MENU, "return to menu works")
	print("TOWER_BASE_PASS: tactical illustration, painted hotspots, composition, cores, relic UI, departure and return")
	quit()
