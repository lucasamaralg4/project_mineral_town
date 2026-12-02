extends SceneTree

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	var gm = root.get_node_or_null("GameManager")
	var ss = root.get_node_or_null("SaveSystem")
	assert(gm != null, "GameManager autoload missing")
	assert(ss != null, "SaveSystem autoload missing")

	gm.reset_new_game()

	# 1. Rucksack starts at LEVEL_0 (2 slots), equipped_tool empty, rucksack empty
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_0, "Expected LEVEL_0 at new_game")
	assert(gm.get_rucksack_capacity() == 2, "Expected capacity 2 at LEVEL_0")
	assert(gm.equipped_tool.is_empty(), "Expected equipped_tool empty at new_game")
	assert(gm.rucksack_tools.size() == 2, "Expected 2 tool slots")
	assert(gm.rucksack_items.size() == 2, "Expected 2 item slots")
	for s in gm.rucksack_tools:
		assert(s.is_empty(), "Expected empty rucksack_tools at new_game")

	# 2. ToolChest has 64 slots with the 6 starter tools from tool_chest.cc
	var chest: Array = gm.get_tool_chest()
	assert(chest.size() == 64, "Expected ToolChest capacity 64")
	var expected_ids := ["Sickle", "Axe", "Hoe", "Hammer", "WateringCan", "pedometer"]
	for i in range(expected_ids.size()):
		assert(String(chest[i].get("id", "")) == expected_ids[i], "Expected chest[%d] == %s, got %s" % [i, expected_ids[i], str(chest[i])])

	# 3. Swap tools between ToolChest and Equipped / Rucksack
	assert(gm.swap_tool_with_chest(-1, 2), "Equipping Hoe from chest[2] failed")
	assert(String(gm.equipped_tool.get("id", "")) == "Hoe", "Expected Hoe equipped")
	assert(gm.get_tool_chest()[2].is_empty(), "Expected chest[2] empty after equip")

	assert(gm.swap_tool_with_chest(0, 4), "Taking WateringCan from chest[4] to rucksack[0] failed")
	assert(String(gm.rucksack_tools[0].get("id", "")) == "WateringCan", "Expected WateringCan in rucksack[0]")
	assert(gm.get_tool_chest()[4].is_empty(), "Expected chest[4] empty")

	# 4. Rucksack upgrades (LEVEL_0 -> LEVEL_1 -> LEVEL_2)
	assert(gm.upgrade_rucksack(), "Upgrade 0->1 failed")
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_1 and gm.get_rucksack_capacity() == 4, "Expected LEVEL_1 (4)")
	assert(gm.rucksack_tools.size() == 4 and gm.rucksack_items.size() == 4, "Expected size 4")
	assert(String(gm.rucksack_tools[0].get("id", "")) == "WateringCan", "WateringCan lost after upgrade")

	assert(gm.upgrade_rucksack(), "Upgrade 1->2 failed")
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_2 and gm.get_rucksack_capacity() == 8, "Expected LEVEL_2 (8)")
	assert(gm.rucksack_tools.size() == 8 and gm.rucksack_items.size() == 8, "Expected size 8")
	assert(not gm.upgrade_rucksack(), "Upgrade past LEVEL_2 should return false")

	# 5. Save & Load roundtrip preserves rucksack_level and tool_chest
	assert(ss.save_game(1), "Save slot 1 failed")
	gm.reset_new_game()
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_0, "Reset check failed")
	assert(ss.load_game(1), "Load slot 1 failed")
	assert(gm.rucksack_level == gm.RucksackLevel.LEVEL_2, "Loaded rucksack_level mismatch")
	assert(String(gm.equipped_tool.get("id", "")) == "Hoe", "Loaded equipped_tool mismatch")
	assert(String(gm.rucksack_tools[0].get("id", "")) == "WateringCan", "Loaded rucksack_tools[0] mismatch")
	assert(gm.get_tool_chest()[2].is_empty(), "Loaded chest[2] should stay empty")
	assert(String(gm.get_tool_chest()[5].get("id", "")) == "pedometer", "Loaded chest[5] should be pedometer")

	# 6. FarmHouse Chest (Baú) interaction & ToolBoxUI check
	var house_scene = load("res://scenes/farm_house.tscn")
	var house = house_scene.instantiate()
	root.add_child(house)
	await process_frame

	# Baú (Chest) fica no canto inferior direito (216, 160): testar abordagem pela esquerda (x=190, y=160, RIGHT) e por cima (x=212, y=134, DOWN)
	house.player.is_acting = false
	house.player.global_position = Vector2(190, 160)
	house.player.apply_facing_from_vec(Vector2i(1, 0))
	assert(house._can_interact_with_toolbox(), "Expected Chest interaction from left (190, 160) facing RIGHT")

	house.player.global_position = Vector2(212, 134)
	house.player.apply_facing_from_vec(Vector2i(0, 1))
	assert(house._can_interact_with_toolbox(), "Expected Chest interaction from above (212, 134) facing DOWN")

	house.tool_box_ui.open_tool_box()
	assert(house.tool_box_ui.is_open_ui, "ToolBoxUI should open")
	# Ao carregar o save no passo 5, a mochila ficou LEVEL_2; testar LEVEL_0 ocultando slots bloqueados
	gm.reset_new_game()
	house.tool_box_ui.refresh()
	assert(house.tool_box_ui._ruck_slots[1].visible, "Slot 0 must be visible at LEVEL_0")
	assert(house.tool_box_ui._ruck_slots[2].visible, "Slot 1 must be visible at LEVEL_0")
	for k in range(2, 8):
		assert(not house.tool_box_ui._ruck_slots[k + 1].visible, "Locked slot %d must be hidden at LEVEL_0" % k)
	house.tool_box_ui.close_tool_box()
	assert(not house.tool_box_ui.is_open_ui, "ToolBoxUI should close")
	house.queue_free()

	print("VERIFY_INVENTORY_TOOLBOX_OK")
	quit(0)
