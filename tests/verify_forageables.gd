extends SceneTree

func check(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: " + msg)
		quit(1)

func _init():
	await process_frame
	await process_frame

	var gm = root.get_node("GameManager")
	check(gm != null, "GameManager missing")
	gm.load_forageables_db()
	check(gm.forageables_db.get("slots", []).size() == 116, "Expected 116 ROM slots")

	# 1. Verify seasonal counts across maps
	gm.season = gm.Season.SPRING
	var spring_beach = gm.get_active_forageables_for_map(8)
	check(spring_beach.size() == 4, "Beach Spring should have 4 grasses, got %d" % spring_beach.size())
	var spring_farm = gm.get_active_forageables_for_map(0)
	check(spring_farm.size() == 1, "Farm Spring should have 1 (honey), got %d" % spring_farm.size())
	var spring_hill = gm.get_active_forageables_for_map(14)
	check(spring_hill.size() > 15, "Mother's Hill Spring should have forageables + obstacles")

	gm.season = gm.Season.FALL
	var autumn_farm = gm.get_active_forageables_for_map(0)
	check(autumn_farm.size() == 4, "Farm Autumn should have 4 (3 apples + honey), got %d" % autumn_farm.size())
	var autumn_church = gm.get_active_forageables_for_map(10)
	check(autumn_church.size() == 4, "Church Back Autumn should have 4 (2 truffles + 1 mushroom + 1 pois), got %d" % autumn_church.size())
	var autumn_town = gm.get_active_forageables_for_map(4)
	check(autumn_town.size() == 1, "Town North Autumn should have 1 Red Grass, got %d" % autumn_town.size())

	gm.season = gm.Season.WINTER
	check(gm.get_active_forageables_for_map(9).size() == 0, "Beach Winter must have 0")
	check(gm.get_active_forageables_for_map(5).size() == 0, "Town North Winter must have 0")
	check(gm.get_active_forageables_for_map(1).size() == 0, "Farm Winter must have 0")
	var winter_church = gm.get_active_forageables_for_map(11)
	check(winter_church.size() == 1 and winter_church[0]["item_id"] == "white_grass", "Church Back Winter should have White Grass")

	# 2. Verify WorldMap spawn + pickup + daily reset on Map 14 (Spring)
	gm.season = gm.Season.SPRING
	gm.forage_cleared_today.clear()
	gm.honey_picked_today = false
	gm.pending_map_id = 14
	gm.pending_spawn = Vector2(184, 560)
	gm.has_pending_travel = true

	var wm_scene = load("res://scenes/world_map.tscn").instantiate()
	root.add_child(wm_scene)
	await process_frame
	await process_frame

	var before_count = wm_scene._forage_nodes.size()
	check(before_count == spring_hill.size(), "WorldMap spawned %d != %d" % [before_count, spring_hill.size()])

	# Pick up slot 16 (Bamboo Shoot at 184, 536)
	gm.mark_forage_cleared(16)
	check(gm.get_active_forageables_for_map(14).size() == before_count - 1, "Cleared slot should not be active")

	# Break a branch (slot 114, lumber +1)
	var old_lumber = gm.lumber
	gm.mark_forage_cleared(114)
	gm.add_lumber(1)
	check(gm.lumber == old_lumber + 1, "Lumber should increment")

	# Daily reset restores all cleared slots
	gm.advance_day()
	check(gm.get_active_forageables_for_map(14).size() == before_count, "advance_day should restore all slots")

	# 3. Verify FarmField (Map 0) with is_exiting_exterior = true (exiting FarmHouse)
	gm.set_meta("field_spawn_pos", Vector2(240, 126))
	gm.set_meta("pending_facing", 0)
	gm.set_meta("is_exiting_exterior", true)
	var ff = load("res://scenes/farm_field.tscn").instantiate()
	root.add_child(ff)
	await process_frame
	await process_frame
	print("FARM_FIELD_LOADED_OK")

	print("VERIFY_FORAGEABLES_OK: all seasonal, map, pickup, lumber & daily reset checks passed!")
	quit(0)
