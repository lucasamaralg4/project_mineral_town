extends SceneTree

## verify_save_rom_parity.gd
## Verifica paridade do SaveSystem v2 com a ROM:
## - Valores iniciais de RelationshipState (friendship = 50, love = 0, etc.)
## - Bachelorette/HarvestSprite/Npc DayUpdate()
## - StoryState (tool_levels, farm_house, seen_events, shipping_stats, recipes)
## - Ciclo completo save_game() / load_game() no slot 2 (sem sujar slot 1)
## - Migração de save v1 legado para v2

const RelationshipStateScript := preload("res://scripts/relationship_state.gd")

func _init() -> void:
	await process_frame

	var gm = root.get_node_or_null("GameManager")
	var ss = root.get_node_or_null("SaveSystem")
	assert(gm != null, "GameManager autoload missing")
	assert(ss != null, "SaveSystem autoload missing")

	# 1. Estado inicial fiel à ROM
	gm.reset_new_game()
	assert(gm.gold == 500, "Initial gold must be 500")
	assert(gm.max_stamina == 150, "Initial max_stamina must be 150")
	assert(gm.relationships.get_friendship("popuri") == 50, "Initial friendship must be 50")
	assert(gm.relationships.get_love("popuri") == 0, "Initial love must be 0")
	assert(gm.story.tool_levels.size() == 6, "Must have 6 ToolLevel entries")
	assert(gm.story.farm_house["upgrade_level"] == 0, "Initial house upgrade_level must be 0")

	# 2. Mutações de relacionamento, história, ferramentas e casa
	gm.relationships.mark_spoken("popuri") # 1a vez -> met=true
	gm.relationships.mark_spoken("popuri") # 2a vez -> spoken_today=true
	gm.relationships.add_friendship("popuri", 15)
	gm.relationships.add_love("popuri", 1200)
	gm.relationships.record_player_event("popuri")
	gm.relationships.start_sprite_task("chef", RelationshipStateScript.SpriteTask.TASK_WATER, 3)

	gm.story.mark_event_seen("intro_thomas_farm")
	gm.story.add_tool_exp("Hoe", 420)
	gm.story.set_tool_level("Hoe", 2)
	gm.story.farm_house["upgrade_level"] = 1
	gm.story.farm_house["has_kitchen"] = true
	gm.story.farm_house["has_kitchen_knife"] = true
	gm.story.record_shipped_item("turnip", 5)
	gm.story.learn_recipe("boiled_egg")

	# 3. Save & Load no slot 2
	assert(ss.save_game(2), "save_game(2) failed")
	gm.reset_new_game()
	assert(gm.relationships.get_love("popuri") == 0, "Reset should clear love")
	assert(not gm.story.has_seen_event("intro_thomas_farm"), "Reset should clear seen_events")

	assert(ss.load_game(2), "load_game(2) failed")
	assert(gm.relationships.has_met("popuri"), "Popuri met must persist")
	assert(gm.relationships.get_friendship("popuri") == 65, "Popuri friendship must be 65")
	assert(gm.relationships.get_love("popuri") == 1200, "Popuri love must be 1200")
	assert(int(gm.relationships.ensure_npc("popuri")["player_events"]) == 1, "Popuri player_events must be 1")
	assert(int(gm.relationships.ensure_npc("chef")["work_days_left"]) == 3, "Chef work_days_left must be 3")
	assert(gm.story.has_seen_event("intro_thomas_farm"), "Story event flag must persist")
	assert(gm.story.get_tool_level("Hoe") == 2, "Hoe tool level must persist")
	assert(bool(gm.story.farm_house["has_kitchen"]), "Kitchen upgrade must persist")
	assert(int(gm.story.shipping_stats["turnip"]["amount_shipped"]) == 5, "Shipping stats must persist")
	assert(bool(gm.story.recipes.get("boiled_egg", false)), "Recipes must persist")

	# 4. DayUpdate fiel à ROM
	gm.relationships.day_update()
	assert(gm.relationships.get_love("popuri") == 1400, "Popuri spoke today -> +200 love")
	assert(int(gm.relationships.ensure_npc("chef")["work_days_left"]) == 2, "Chef work_days_left decrements")
	assert(gm.relationships.get_friendship("chef") == 48, "Working sprite loses 2 friendship/day")

	# 5. Migração v1 -> v2
	var v1_data := {
		"version": 1,
		"map": "Farm Field",
		"map_id": 0,
		"time": {"year": 1, "season": 0, "day": 5, "weekday": 4, "hour": 8, "minute": 30},
		"money": {"gold": 1234, "pending_shipping": 0, "pending_items": []},
		"met_npcs": {"ann": true}
	}
	ss._apply_save_dict(v1_data)
	assert(gm.gold == 1234, "v1 gold preserved")
	assert(gm.relationships.has_met("ann"), "v1 met_npcs migrated to RelationshipState")
	assert(gm.relationships.get_friendship("ann") == 50, "v1 migrated NPC starts with ROM friendship 50")

	ss.delete_save(2)
	print("VERIFY_SAVE_ROM_PARITY_OK")
	quit(0)
