extends RefCounted
## Text remains in the localization CSV; only staging instructions live here.

const STRINGS := "res://resources/text/story_dialogue_strings.csv"
const SPEAKERS := {"eir": "player_warrior", "lena": "player_mage", "kade": "player_rogue", "lyra": "player_cleric"}

static func lines(sequence: String) -> Array:
	var result: Array = []
	var file := FileAccess.open(STRINGS, FileAccess.READ)
	if file == null: return result
	var prefix := "story.ch01.%s." % sequence
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.is_empty(): continue
		var key := String(row[0])
		if not key.begins_with(prefix): continue
		var parts := key.split(".")
		if parts.size() != 5: continue # Exclude chapter titles.
		var speaker := String(parts[3])
		var narrator := speaker == "narration"
		result.append({
			"speaker_id": "$narrator" if narrator else SPEAKERS.get(speaker, ""),
			"speaker_name": "" if narrator else GameText.text("roguelite.space.resident.%s.name" % speaker),
			"text_key": key,
			"portrait_action": "keep" if narrator else "show",
			"emotion": "neutral",
		})
	return result

static func first_battle_payload(party_ids: Array = ["player_warrior", "player_mage", "player_cleric", "player_rogue"]) -> Dictionary:
	# Hand-authored clearing, not a seeded random generator. Axial hex radius 6.
	var tiles: Array = []
	for q in range(-6, 7):
		for r in range(-6, 7):
			if absi(q + r) > 6: continue
			tiles.append({"cell": [q, r], "height": 0, "surface_id": "none",
				"terrain_variant": "brush" if Vector2i(q, r) in [Vector2i(-4, -1), Vector2i(-3, -2), Vector2i(1, -4), Vector2i(2, -4)] else "plains",
				"tile_type": "normal"})
	var player_spawns: Array = []
	var player_cells := [[0, 3], [-1, 4], [1, 3], [0, 4]]
	for i in range(mini(party_ids.size(), player_cells.size())):
		player_spawns.append({"unit_id": party_ids[i], "cell": player_cells[i]})
	return {
		"story_encounter_id": "ch01.first_battle", "encounter_id": "ch01.first_battle",
		"battle_seed": 101, "theme_id": "story_grassland", "battle_profile_id": "story_first_battle",
		"difficulty_id": "story_first_battle", "roguelite_battle_difficulty": "normal", "note": "",
		"hex_mode": true, "map_radius": 6, "area_tile_cache": tiles,
		"enemy_unit_ids": ["enemy_boar", "enemy_boar", "enemy_boar"],
		"player_spawn_cache": player_spawns,
		"enemy_spawn_cache": [
			{"unit_id": "enemy_boar", "cell": [0, -3]},
			{"unit_id": "enemy_boar", "cell": [-1, -3]},
			{"unit_id": "enemy_boar", "cell": [1, -4]}],
	}
